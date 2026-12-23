// Puente entre el juego (UDP, solo en este ordenador) y la sala de la web (WebSocket). Lo abre el propio juego y se cierra solo
// cuando el juego deja de hablar.  puente.exe <puerto UDP>
//   juego -> puente (tabuladores):  C código nombre puesto llave web    entrar o seguir en una sala (se repite: es también el latido)
//                                   X salir   Y ... posición, a todos    P puesto ... a uno    J clave valor    S sortear
//   puente -> juego:                Y puesto ...    P puesto ...    E yo conectado código tam equipos lleno n:nombre;n:nombre...
// En la sala, lo nuestro empieza por MU1 para no mezclarse con lo de los juegos de GBA.
using System;
using System.Collections.Generic;
using System.Net;
using System.Net.Sockets;
using System.Net.WebSockets;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;

static class Puente {
  static readonly Encoding L1 = Encoding.GetEncoding(28591);
  static readonly object cerrojo = new object();
  static UdpClient udp; static IPEndPoint juego; static DateTime visto = DateTime.UtcNow;
  static string sala = "", nombre = "", puesto = "0", llave = "", web = "", estado = "", lleno = "0";
  static ClientWebSocket ws; static int yo, tam = 3, equipos = 2, vuelta; static List<int> otros = new List<int>();
  static readonly Queue<KeyValuePair<bool, byte[]>> cola = new Queue<KeyValuePair<bool, byte[]>>();
  static readonly SemaphoreSlim hay = new SemaphoreSlim(0);

  static void AlJuego(string t) { var b = L1.GetBytes(t); try { if (juego != null) udp.Send(b, b.Length, juego); } catch { } }
  static void Encolar(bool texto, byte[] b, bool prescindible) {
    lock (cerrojo) { if (ws == null || ws.State != WebSocketState.Open || (prescindible && cola.Count > 20) || cola.Count > 2000) return; cola.Enqueue(new KeyValuePair<bool, byte[]>(texto, b)); }
    hay.Release();
  }
  static void Texto(string t) { Encolar(true, Encoding.UTF8.GetBytes(t), false); }
  static void Carta(int para, string t, bool prescindible) {
    var d = L1.GetBytes("MU1\t" + t); var b = new byte[d.Length + 4];
    b[0] = (byte)para; b[1] = (byte)d.Length; b[2] = (byte)(d.Length >> 8); b[3] = (byte)(d.Length >> 16);
    Buffer.BlockCopy(d, 0, b, 4, d.Length); Encolar(false, b, prescindible);
  }
  static string Limpio(string s) { return Regex.Replace(s, "[^A-Za-z0-9_-]", ""); }
  static DateTime pedido;
  static void Sentarse() { pedido = DateTime.UtcNow; Texto("{\"t\":\"sentarse\",\"nombre\":\"" + Limpio(nombre) + "\",\"llave\":\"" + Limpio(llave) + "\",\"puesto\":" + puesto + "}"); }
  static void Estado() { AlJuego("E\t" + yo + "\t" + (ws != null && ws.State == WebSocketState.Open ? 1 : 0) + "\t" + sala + "\t" + tam + "\t" + equipos + "\t" + lleno + "\t" + estado); }

  static void DelJuego(string t) {
    int i = t.IndexOf('\t'); string c = i < 0 ? t : t.Substring(0, i), r = i < 0 ? "" : t.Substring(i + 1);
    if (c == "Y") { foreach (int n in otros.ToArray()) Carta(n, t, true); }
    else if (c == "P") { int j = r.IndexOf('\t'); int n; if (j > 0 && int.TryParse(r.Substring(0, j), out n) && n > 0 && n < 25) Carta(n, "P\t" + r.Substring(j + 1), false); }
    else if (c == "C") {
      var p = r.Split('\t'); if (p.Length < 5) return;
      int n; if (!int.TryParse(p[2], out n)) return;
      bool otra = p[0] != sala || p[4] != web || p[3] != llave, cambio = p[2] != puesto || p[1] != nombre;
      sala = p[0]; nombre = p[1]; puesto = n.ToString(); llave = p[3]; web = p[4];
      if (otra) Reconectar(); else if (cambio) { lleno = "0"; Sentarse(); }
      else if (yo == 0 && lleno == "0" && (DateTime.UtcNow - pedido).TotalSeconds > 4) Sentarse();
      Estado();
    }
    else if (c == "X") { sala = ""; Reconectar(); }
    else if (c == "J") { var p = r.Split('\t'); int v; if (p.Length > 1 && int.TryParse(p[1], out v)) Texto("{\"t\":\"ajuste\",\"k\":\"" + Limpio(p[0]) + "\",\"v\":" + v + "}"); }
    else if (c == "S") Texto("{\"t\":\"sortear\"}");
  }

  static void Reconectar() {
    int v = ++vuelta; yo = 0; estado = ""; lleno = "0"; otros = new List<int>();
    var viejo = ws; ws = null; lock (cerrojo) cola.Clear();
    if (viejo != null) Task.Run(async () => { try { await viejo.CloseAsync(WebSocketCloseStatus.NormalClosure, "", new CancellationTokenSource(2000).Token); } catch { } try { viejo.Dispose(); } catch { } });
    if (sala != "") Task.Run(() => Mantener(v));
  }
  static async Task Mantener(int v) {
    int espera = 1000;
    while (v == vuelta) {
      var w = new ClientWebSocket(); w.Options.KeepAliveInterval = TimeSpan.FromSeconds(20);
      try {
        await w.ConnectAsync(new Uri(web + "/sala?codigo=" + Uri.EscapeDataString(sala)), new CancellationTokenSource(12000).Token);
        if (v != vuelta) { w.Dispose(); return; }
        ws = w; espera = 1000; Sentarse();
        var manda = Mandar(w, v); await Leer(w, v);
      } catch (Exception) { }
      if (v != vuelta) return;
      yo = 0; estado = ""; otros = new List<int>(); lock (cerrojo) cola.Clear(); Estado();
      try { w.Dispose(); } catch { }
      await Task.Delay(espera); espera = Math.Min(espera * 2, 15000);
    }
  }
  static async Task Mandar(ClientWebSocket w, int v) {
    try {
      while (v == vuelta && w.State == WebSocketState.Open) {
        if (!await hay.WaitAsync(25000)) { await w.SendAsync(new ArraySegment<byte>(Encoding.UTF8.GetBytes("ping")), WebSocketMessageType.Text, true, CancellationToken.None); continue; }
        while (true) {
          if (v != vuelta) { hay.Release(); return; }        // el aviso era para la conexión nueva
          KeyValuePair<bool, byte[]> x; lock (cerrojo) { if (cola.Count == 0) break; x = cola.Dequeue(); }
          await w.SendAsync(new ArraySegment<byte>(x.Value), x.Key ? WebSocketMessageType.Text : WebSocketMessageType.Binary, true, new CancellationTokenSource(15000).Token);
        }
      }
    } catch { try { w.Abort(); } catch { } }
  }
  static async Task Leer(ClientWebSocket w, int v) {
    var trozo = new byte[65536]; var todo = new System.IO.MemoryStream();
    while (v == vuelta && w.State == WebSocketState.Open) {
      var r = await w.ReceiveAsync(new ArraySegment<byte>(trozo), CancellationToken.None);
      if (r.MessageType == WebSocketMessageType.Close) return;
      todo.Write(trozo, 0, r.Count); if (todo.Length > 4000000) return;
      if (!r.EndOfMessage) continue;
      var b = todo.ToArray(); todo.SetLength(0);
      if (r.MessageType == WebSocketMessageType.Text) DeLaSala(Encoding.UTF8.GetString(b)); else Cartas(b);
    }
  }
  static void Cartas(byte[] b) {
    for (int p = 0; p + 4 <= b.Length;) {
      int n = b[p], f = p + 4 + (b[p + 1] | b[p + 2] << 8 | b[p + 3] << 16); if (f > b.Length) return;
      string t = L1.GetString(b, p + 4, f - p - 4); p = f;
      if (!t.StartsWith("MU1\t") || t.Length > 60000) continue;
      int i = t.IndexOf('\t', 4); if (i < 0) continue;
      string c = t.Substring(4, i - 4); if (c == "Y" || c == "P") AlJuego(c + "\t" + n + t.Substring(i));
    }
  }
  static void DeLaSala(string t) {
    var m = Regex.Match(t, "^\\{\"t\":\"(\\w+)\""); if (!m.Success) return;
    if (m.Groups[1].Value == "sentado") { yo = int.Parse(Regex.Match(t, "\"puesto\":(\\d+)").Groups[1].Value); lleno = "0"; if (t.Contains("\"sorteo\":true")) AlJuego("Z\t" + yo); }
    else if (m.Groups[1].Value == "ocupado") lleno = "1";
    else if (m.Groups[1].Value == "nopuede") AlJuego("N");
    else if (m.Groups[1].Value == "estado") {
      var l = new List<string>(); var o = new List<int>();
      foreach (Match j in Regex.Matches(t, "\"(\\d+)\":\\{\"nombre\":\"(\\w*)\",\"jugando\":\\w+,\"conectado\":(true|false)")) {
        if (j.Groups[3].Value != "true") continue;
        int n = int.Parse(j.Groups[1].Value); l.Add(n + ":" + j.Groups[2].Value); if (n != yo) o.Add(n);
      }
      var a = Regex.Match(t, "\"tam\":(\\d+)"); if (a.Success) tam = int.Parse(a.Groups[1].Value);
      a = Regex.Match(t, "\"equipos\":(\\d+)"); if (a.Success) equipos = int.Parse(a.Groups[1].Value);
      estado = string.Join(";", l.ToArray()); otros = o;
    } else return;
    Estado();
  }

  static int Main(string[] a) {
    ServicePointManager.SecurityProtocol |= (SecurityProtocolType)3072;
    try { udp = new UdpClient(new IPEndPoint(IPAddress.Loopback, a.Length > 0 ? int.Parse(a[0]) : 47810)); } catch { return 1; }      // ya hay uno abierto
    try { udp.Client.IOControl(-1744830452, new byte[] { 0 }, null); } catch { }                                                   // que un juego cerrado no corte la escucha
    udp.Client.ReceiveTimeout = 1000; udp.Client.ReceiveBufferSize = 1 << 20;
    while ((DateTime.UtcNow - visto).TotalSeconds < 12) {
      try {
        var de = new IPEndPoint(IPAddress.Any, 0); var b = udp.Receive(ref de);
        if (!IPAddress.IsLoopback(de.Address)) continue;
        juego = de; visto = DateTime.UtcNow; DelJuego(L1.GetString(b));
      } catch (SocketException) { } catch (Exception) { }
    }
    sala = ""; Reconectar(); Thread.Sleep(500); return 0;
  }
}
