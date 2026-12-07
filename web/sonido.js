class Sonido extends AudioWorkletProcessor {
  constructor() {
    super()
    this.n = 1 << 15; this.b = new Int16Array(this.n * 2); this.e = 0; this.l = 0; this.espera = true
    this.port.onmessage = ({data}) => {
      for (let i = 0; i < data.length; i += 2) { const k = (this.e++ % this.n) * 2; this.b[k] = data[i]; this.b[k + 1] = data[i + 1] }
      if (this.e - this.l > 9600) this.l = this.e - 3600            // demasiado retraso: se salta un trozo
    }
  }
  process(_, [s]) {
    const iz = s[0], de = s[1] || s[0], h = this.e - this.l
    if (this.espera && h > 2400) this.espera = false
    if (h < iz.length) this.espera = true
    if (!this.espera) for (let i = 0; i < iz.length; i++) { const k = (this.l++ % this.n) * 2; iz[i] = this.b[k] / 32768; de[i] = this.b[k + 1] / 32768 }
    return true
  }
}
registerProcessor('sonido', Sonido)
