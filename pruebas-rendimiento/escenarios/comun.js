// Flujo que repiten los escenarios: enviar la foto a la API del backend (la que usa la app),
// descargar el resultado y comprobar que es el de esa solicitud y de ese usuario.
// Escenario fijo: misma imagen, filtro y parámetros en todas las solicitudes.
import http from 'k6/http';
import crypto from 'k6/crypto';
import exec from 'k6/execution';
import { sleep } from 'k6';
import { Counter, Rate, Trend } from 'k6/metrics';

const API = __ENV.API_URL || 'http://localhost:8080';
const IMAGEN = 'foto_propia_1200x900.webp';
const FOTO = open(`../datos/imagenes/${IMAGEN}`, 'b');
const USUARIOS = JSON.parse(open('../datos/tokens.json'));
const REFERENCIA = JSON.parse(open('../datos/referencias.json'))[IMAGEN];

const tiempoCompleto = new Trend('tiempo_completo', true);
const exitos = new Counter('exitos');
const rechazos = new Counter('rechazos');
const errores = new Counter('errores');
const fallidas = new Rate('fallidas');
const noCorresponde = new Counter('correspondencia_fallida');

// etapas: [{ nombre, usuarios, segundos, rampa, pausa }]
export function plan(etapas) {
  const stages = [];
  const ventanas = [];
  let reloj = 0;
  for (const e of etapas) {
    const rampa = e.rampa || 0;
    stages.push({ duration: `${rampa}s`, target: e.usuarios });
    stages.push({ duration: `${e.segundos}s`, target: e.usuarios });
    ventanas.push({ nombre: e.nombre, usuarios: e.usuarios, desde: reloj, hasta: reloj + rampa + e.segundos });
    reloj += rampa + e.segundos;
    if (e.pausa) {
      stages.push({ duration: '0s', target: 0 });
      stages.push({ duration: `${e.pausa}s`, target: 0 });
      reloj += e.pausa;
    }
  }
  return { stages, ventanas };
}

export function opciones(stages, extra) {
  return Object.assign({
    scenarios: {
      usuarios: { executor: 'ramping-vus', startVUs: 0, stages, gracefulRampDown: '120s', gracefulStop: '120s' },
    },
    summaryTrendStats: ['min', 'med', 'avg', 'p(95)', 'max'],
    // Se descarta el cuerpo salvo donde se pide, para no gastar memoria en el generador.
    discardResponseBodies: true,
  }, extra || {});
}

export function iterar(ventanas, pausa) {
  const segundos = (Date.now() - exec.scenario.startTime) / 1000;
  const ventana = ventanas.find((v) => segundos < v.hasta) || ventanas[ventanas.length - 1];
  const etiquetas = { etapa: ventana.nombre };
  // Cada usuario virtual usa siempre su propia cuenta.
  const indice = (exec.vu.idInTest - 1) % USUARIOS.length;
  const yo = USUARIOS[indice];
  const otro = USUARIOS[(indice + 1) % USUARIOS.length];
  const auth = (u) => ({ Authorization: `Bearer ${u.token}` });

  const fila = { inicio: new Date().toISOString(), etapa: ventana.nombre, usuario: yo.usuario };
  const inicio = Date.now();
  const envio = http.post(`${API}/api/procesamientos`,
    { imagen: http.file(FOTO, IMAGEN, 'image/webp'), filtro: 'media', nivel: 'fuerte' },
    { headers: auth(yo), responseType: 'text', timeout: '150s', tags: { paso: 'procesar', etapa: ventana.nombre } });
  fila.http = envio.status;
  fila.ms_post = envio.timings.duration;
  let cuerpo = {};
  try { cuerpo = envio.json(); } catch (_) { /* sin cuerpo JSON: vencimiento o conexión cortada */ }
  fila.id = cuerpo.id || cuerpo.procesamientoId || null;
  fila.codigo = cuerpo.codigo || null;

  let correcto = false;
  if (envio.status === 201) {
    const descarga = http.get(cuerpo.resultadoUrl,
      { responseType: 'binary', timeout: '60s', tags: { paso: 'descarga', etapa: ventana.nombre, name: 'descarga' } });
    fila.ms_completo = Date.now() - inicio;
    fila.ms_descarga = descarga.timings.duration;
    if (descarga.status === 200) {
      fila.hash_ok = crypto.sha256(descarga.body, 'hex') === REFERENCIA;
      const propio = http.get(`${API}/api/procesamientos/${cuerpo.id}`,
        { headers: auth(yo), tags: { paso: 'verificar', etapa: ventana.nombre, name: 'detalle_propio' } }).status;
      const ajeno = http.get(`${API}/api/procesamientos/${cuerpo.id}`, {
        headers: auth(otro), tags: { paso: 'verificar', etapa: ventana.nombre, name: 'detalle_ajeno' },
        responseCallback: http.expectedStatuses(404),
      }).status;
      fila.usuario_ok = propio === 200 && ajeno === 404 && cuerpo.resultadoClave.includes(yo.id);
      correcto = fila.hash_ok && fila.usuario_ok;
      if (!correcto) noCorresponde.add(1, etiquetas);
    }
  }

  if (correcto) {
    fila.resultado = 'exito';
    exitos.add(1, etiquetas);
    tiempoCompleto.add(fila.ms_completo, etiquetas);
  } else if (envio.status === 429) {
    fila.resultado = 'rechazo';
    rechazos.add(1, etiquetas);
  } else {
    fila.resultado = 'error';
    errores.add(1, etiquetas);
  }
  fallidas.add(!correcto, etiquetas);
  console.log(JSON.stringify(fila));
  if (pausa) sleep(pausa);
}
