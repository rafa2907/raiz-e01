CREATE TABLE IF NOT EXISTS lotes (
    id SERIAL PRIMARY KEY,
    codigo_lote VARCHAR(64) UNIQUE NOT NULL,
    planta_origen VARCHAR(16) NOT NULL CHECK (planta_origen IN ('BEN-COA', 'BEN-HUA', 'BEN-COR')),
    finca_productor VARCHAR(120) NOT NULL,
    proceso VARCHAR(64) NOT NULL,
    fecha_beneficiado DATE NOT NULL,
    humedad_pct NUMERIC(4,2) NOT NULL CHECK (humedad_pct >= 0 AND humedad_pct <= 100),
    puntaje_sca NUMERIC(4,2) NOT NULL CHECK (puntaje_sca >= 0 AND puntaje_sca <= 100),
    peso_kg NUMERIC(10,2) NOT NULL CHECK (peso_kg > 0),
    estado_exportacion VARCHAR(48) NOT NULL DEFAULT 'LISTO_EXPORTACION',
    responsable_uid VARCHAR(64) NOT NULL,
    hash_integridad CHAR(64) NOT NULL,
    creado_en TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_lotes_planta ON lotes (planta_origen);
CREATE INDEX IF NOT EXISTS idx_lotes_creado_en ON lotes (creado_en DESC);

INSERT INTO lotes (
    codigo_lote, planta_origen, finca_productor, proceso,
    fecha_beneficiado, humedad_pct, puntaje_sca, peso_kg,
    estado_exportacion, responsable_uid, hash_integridad
) VALUES
(
    'GLC-2026-COA-001', 'BEN-COA', 'Finca La Niebla (Coatepec)', 'Lavado',
    '2026-10-18', 11.20, 86.50, 1250.00,
    'APROBADO_UE', 'imendoza',
    encode(sha256('GLC-2026-COA-001|BEN-COA|Finca La Niebla (Coatepec)|Lavado|2026-10-18|11.20|86.50|1250.00|imendoza'::bytea), 'hex')
),
(
    'GLC-2026-COA-002', 'BEN-COA', 'Finca Briones (Coatepec)', 'Honey',
    '2026-10-24', 11.40, 87.25, 980.00,
    'EN_TRANSITO_ROTTERDAM', 'imendoza',
    encode(sha256('GLC-2026-COA-002|BEN-COA|Finca Briones (Coatepec)|Honey|2026-10-24|11.40|87.25|980.00|imendoza'::bytea), 'hex')
),
(
    'GLC-2026-HUA-001', 'BEN-HUA', 'Finca Cerro Alto (Huatusco)', 'Natural',
    '2026-10-29', 10.90, 85.75, 1600.00,
    'APROBADO_UE', 'preyes',
    encode(sha256('GLC-2026-HUA-001|BEN-HUA|Finca Cerro Alto (Huatusco)|Natural|2026-10-29|10.90|85.75|1600.00|preyes'::bytea), 'hex')
),
(
    'GLC-2026-COR-001', 'BEN-COR', 'Finca Sierra Negra (Córdoba)', 'Lavado',
    '2026-11-04', 11.10, 88.00, 1120.50,
    'EN_CATACION', 'turibe',
    encode(sha256('GLC-2026-COR-001|BEN-COR|Finca Sierra Negra (Córdoba)|Lavado|2026-11-04|11.10|88.00|1120.50|turibe'::bytea), 'hex')
),
(
    'GLC-2026-COR-002', 'BEN-COR', 'Finca San Bartolo (Córdoba)', 'Lavado',
    '2026-11-12', 11.00, 86.25, 1400.00,
    'LISTO_EXPORTACION', 'turibe',
    encode(sha256('GLC-2026-COR-002|BEN-COR|Finca San Bartolo (Córdoba)|Lavado|2026-11-12|11.00|86.25|1400.00|turibe'::bytea), 'hex')
)
ON CONFLICT (codigo_lote) DO NOTHING;
