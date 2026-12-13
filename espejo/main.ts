// Entrada de reserva para los días de fútbol (Deno Deploy).
// Durante los partidos de LaLiga, las operadoras españolas bloquean direcciones de Cloudflare
// y la web normal no carga. Este programa corre fuera de Cloudflare y reenvía todo a la web de siempre:
// la página, las salas y el resto. No guarda nada: todos acaban en las mismas salas.
const DESTINO = "botpkm.pokeamigos.workers.dev";

// Códigos de cierre que se pueden reenviar tal cual (el juego usa 4003 para «abierta en otra ventana»)
const codigo = (c: number) => (c === 1000 || (c >= 3000 && c <= 4999)) ? c : 1011;

function tunel(req: Request, destino: URL): Response {
  const { socket, response } = Deno.upgradeWebSocket(req);
  socket.binaryType = "arraybuffer";
  const fuera = new WebSocket(destino.href.replace(/^https:/, "wss:"));
  fuera.binaryType = "arraybuffer";
  const cola: (string | ArrayBuffer)[] = [];            // lo que llega antes de que la otra punta esté lista
  socket.onmessage = (e) => fuera.readyState === WebSocket.OPEN ? fuera.send(e.data) : cola.push(e.data);
  fuera.onopen = () => { for (const m of cola.splice(0)) fuera.send(m); };
  fuera.onmessage = (e) => { if (socket.readyState === WebSocket.OPEN) socket.send(e.data); };
  const cerrar = (w: WebSocket, c: number, r: string) => {
    if (w.readyState === WebSocket.OPEN || w.readyState === WebSocket.CONNECTING) {
      try { w.close(codigo(c), r.slice(0, 120)); } catch { /* ya cerrado */ }
    }
  };
  socket.onclose = (e) => cerrar(fuera, e.code, e.reason);
  fuera.onclose = (e) => cerrar(socket, e.code, e.reason);
  socket.onerror = () => cerrar(fuera, 1011, "");
  fuera.onerror = () => cerrar(socket, 1011, "");
  return response;
}

// ¿Hay fútbol ahora? Lo dice https://hayahora.futbol, que vigila qué IPs bloquean las operadoras.
// Sus datos pesan unos 6 MB: se miran como mucho cada 2 minutos y se guarda solo la respuesta.
// El bot de Discord lo pregunta en /futbol para saber qué enlace dar.
let futbol = { bloqueo: false, ips: 0, cuando: 0 };
let mirando: Promise<void> | null = null;
async function mirarFutbol() {
  try {
    const r = await fetch("https://hayahora.futbol/estado/data.json", { headers: { "user-agent": "botpkm-espejo" } });
    if (!r.ok) throw new Error("estado " + r.status);
    const d = await r.json();
    const fresco = Date.now() - Date.parse(String(d.lastUpdate).replace(" ", "T")) < 30 * 60 * 1000;
    const ips = new Set<string>();
    for (const e of d.data || []) {
      const ultimo = e.stateChanges?.[e.stateChanges.length - 1];
      if (ultimo?.state) ips.add(e.ip);
    }
    futbol = { bloqueo: fresco && ips.size > 0, ips: ips.size, cuando: Date.now() };
  } catch (e) {
    console.error("No se pudo mirar si hay fútbol:", e);
    futbol = { ...futbol, cuando: Date.now() };       // se vuelve a intentar dentro de 2 minutos
  }
}
async function estadoFutbol() {
  const viejo = Date.now() - futbol.cuando > 2 * 60 * 1000;
  if (viejo && !mirando) mirando = mirarFutbol().finally(() => { mirando = null; });
  if (futbol.cuando === 0 && mirando) await mirando;  // la primera vez se espera a tener el dato
  return futbol;
}

Deno.serve(async (req) => {
  const u = new URL(req.url);
  if (u.pathname === "/futbol") {
    const f = await estadoFutbol();
    return Response.json({ bloqueo: f.bloqueo, ips: f.ips, hace: f.cuando ? Math.round((Date.now() - f.cuando) / 1000) : null },
      { headers: { "cache-control": "no-store", "access-control-allow-origin": "*" } });
  }
  const destino = new URL(u.pathname + u.search, "https://" + DESTINO);
  if ((req.headers.get("upgrade") || "").toLowerCase() === "websocket") return tunel(req, destino);
  const cabeceras = new Headers(req.headers);
  for (const k of ["host", "origin", "referer", "cf-connecting-ip", "x-forwarded-for", "x-forwarded-host"]) cabeceras.delete(k);
  const r = await fetch(destino, {
    method: req.method,
    headers: cabeceras,
    body: req.method === "GET" || req.method === "HEAD" ? undefined : req.body,
    redirect: "manual",
  });
  const h = new Headers(r.headers);
  const ir = h.get("location");                          // si la web manda a otra página suya, que siga por aquí
  if (ir) h.set("location", ir.replace("https://" + DESTINO, u.origin));
  return new Response(r.body, { status: r.status, statusText: r.statusText, headers: h });
});
