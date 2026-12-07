// Estrés: 8, 16, 32 y 48 usuarios sin pausa entre solicitudes.
// Criterio de parada, fijado antes de correr: más del 50 % de errores o rechazos en una etapa,
// o p95 del procesamiento completo por encima de 60 s, o completar la etapa de 48 usuarios.
import { plan, opciones, iterar } from './comun.js';

const segundos = Number(__ENV.SEGUNDOS || 120);
const rampa = Number(__ENV.RAMPA || 20);
const { stages, ventanas } = plan([8, 16, 32, 48].map((usuarios, i) => ({ nombre: `estres_${i + 1}`, usuarios, segundos, rampa })));

const thresholds = {};
for (const v of ventanas) {
  const limite = (threshold) => ({ threshold, abortOnFail: true, delayAbortEval: `${Math.round(segundos / 2)}s` });
  thresholds[`fallidas{etapa:${v.nombre}}`] = [limite('rate<=0.5')];
  thresholds[`tiempo_completo{etapa:${v.nombre}}`] = [limite('p(95)<=60000')];
}
export const options = opciones(stages, { thresholds });
export default () => iterar(ventanas, 0);
