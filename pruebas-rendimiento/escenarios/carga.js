// Carga: tres niveles crecientes de usuarios simultáneos, con 30 s de pausa entre niveles.
import { plan, opciones, iterar } from './comun.js';

const segundos = Number(__ENV.SEGUNDOS || 180);
const pausa = Number(__ENV.PAUSA || 30);
const { stages, ventanas } = plan([
  { nombre: 'carga_1', usuarios: 2, segundos, pausa },
  { nombre: 'carga_2', usuarios: 4, segundos, pausa },
  { nombre: 'carga_3', usuarios: 8, segundos },
]);
export const options = opciones(stages);
export default () => iterar(ventanas, 1);
