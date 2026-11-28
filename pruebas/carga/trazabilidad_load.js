import http from 'k6/http';
import { check, sleep } from 'k6';

const BASE_URL = __ENV.BASE_URL || 'http://127.0.0.1:8080';
const API_TOKEN = __ENV.API_TOKEN || '';
const QUICK = __ENV.QUICK === '1';

export const options = QUICK
  ? {
      stages: [
        { duration: '5s', target: 5 },
        { duration: '10s', target: 15 },
        { duration: '5s', target: 0 },
      ],
      thresholds: {
        http_req_failed: ['rate<0.01'],
        http_req_duration: ['p(95)<500'],
      },
    }
  : {
      stages: [
        { duration: '20s', target: 10 },
        { duration: '40s', target: 40 },
        { duration: '40s', target: 80 },
        { duration: '20s', target: 0 },
      ],
      thresholds: {
        http_req_failed: ['rate<0.01'],
        http_req_duration: ['p(95)<500'],
      },
    };

export default function () {
  const resHome = http.get(`${BASE_URL}/`, { tags: { op: 'GET /' } });
  check(resHome, { 'home 200': (r) => r.status === 200 });

  const resList = http.get(`${BASE_URL}/api/lotes`, { tags: { op: 'GET /api/lotes' } });
  check(resList, { 'lotes 200': (r) => r.status === 200 });

  const resDetail = http.get(`${BASE_URL}/api/lotes/GLC-2026-COA-001`, {
    tags: { op: 'GET /api/lotes/{id}' },
  });
  check(resDetail, {
    'detalle 200': (r) => r.status === 200,
    'integridad sha256': (r) => r.json('integridad_valida') === true,
  });

  if (API_TOKEN && __ITER % 5 === 0) {
    const code = `GLC-LOAD-${__VU}-${__ITER}`;
    const payload = JSON.stringify({
      codigo_lote: code,
      planta_origen: 'BEN-COA',
      finca_productor: 'Finca Prueba Carga',
      proceso: 'Lavado',
      fecha_beneficiado: '2026-11-27',
      humedad_pct: 11.2,
      puntaje_sca: 86.0,
      peso_kg: 500.0,
      responsable_uid: 'k6load',
    });
    const resPost = http.post(`${BASE_URL}/api/lotes`, payload, {
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${API_TOKEN}`,
      },
      tags: { op: 'POST /api/lotes' },
    });
    check(resPost, { 'post 201': (r) => r.status === 201 });
  }

  sleep(0.3);
}
