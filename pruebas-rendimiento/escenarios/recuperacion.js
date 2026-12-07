// Recuperación: la misma carga que carga_1, inmediatamente después del estrés.
import { plan, opciones, iterar } from './comun.js';

const { stages, ventanas } = plan([{ nombre: 'recuperacion', usuarios: 2, segundos: Number(__ENV.SEGUNDOS || 180) }]);
export const options = opciones(stages);
export default () => iterar(ventanas, 1);
