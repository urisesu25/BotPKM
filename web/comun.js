export const $ = i => document.getElementById(i)
export const recuerda = (k, v) => { try { if (v === undefined) return localStorage[k]; localStorage[k] = v } catch {} }
