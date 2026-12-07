// Calentamiento: 2 usuarios. Sus resultados no entran en el análisis.
import { plan, opciones, iterar } from './comun.js';

const { stages, ventanas } = plan([{ nombre: 'calentamiento', usuarios: 2, segundos: Number(__ENV.SEGUNDOS || 60) }]);
export const options = opciones(stages);
export default () => iterar(ventanas, 1);
