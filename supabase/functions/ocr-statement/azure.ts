/**
 * Azure AI Document Intelligence (v4.0, api-version 2024-11-30), modelo prebuilt-layout.
 * Solo usamos las tablas: los estados de cuenta traen los movimientos tabulados.
 */

export const API_VERSION = '2024-11-30';

export interface AzureCell {
  rowIndex: number;
  columnIndex: number;
  content: string;
  kind?: string;
  rowSpan?: number;
  columnSpan?: number;
}

export interface AzureTable {
  rowCount: number;
  columnCount: number;
  cells: AzureCell[];
}

export interface AnalyzeResult {
  pages?: unknown[];
  tables?: AzureTable[];
}

const dateLike =
  /^\s*(\d{1,4}[-/.]\d{1,2}[-/.]\d{1,4}|\d{1,2}[-/. ][a-zA-Z]{3}[a-zA-Z]*\.?([-/. ]\d{2,4})?)\s*$/;

/** Convierte una tabla de Azure en una cuadrícula de texto. */
export function tableToGrid(table: AzureTable): string[][] {
  const grid = Array.from({ length: table.rowCount }, () => Array(table.columnCount).fill(''));
  for (const cell of table.cells) {
    grid[cell.rowIndex][cell.columnIndex] = cell.content.replace(/\s+/g, ' ').trim();
  }
  return grid.filter((row) => row.some((c) => c !== ''));
}

/** Una tabla parece de movimientos si al menos un tercio de sus filas empieza con fecha. */
export function looksLikeMovements(grid: string[][]): boolean {
  if (grid.length < 2) return false;
  const dated = grid.filter((row) => row.slice(0, 2).some((c) => dateLike.test(c))).length;
  return dated / grid.length >= 1 / 3;
}

/**
 * Junta las tablas de movimientos (un estado de cuenta las parte por página).
 * Se queda con el encabezado de la primera y descarta encabezados repetidos.
 */
export function movementsGrid(result: AnalyzeResult): string[][] {
  const grids = (result.tables ?? []).map(tableToGrid).filter(looksLikeMovements);
  if (grids.length === 0) return [];
  const width = Math.max(...grids.map((g) => g[0]?.length ?? 0));
  const out: string[][] = [];
  let header: string | null = null;
  for (const grid of grids) {
    for (const row of grid) {
      if (row.length !== width) continue;
      const key = row.join('|').toLowerCase();
      const isHeader = !row.slice(0, 2).some((c) => dateLike.test(c));
      if (isHeader) {
        if (header === null) {
          header = key;
          out.push(row);
        } else if (key === header) {
          continue;
        } else {
          out.push(row);
        }
      } else {
        out.push(row);
      }
    }
  }
  return out;
}

export interface AzureConfig {
  endpoint: string;
  key: string;
}

/** Envía el documento y espera el resultado (máx. ~60 s). */
export async function analyzeLayout(
  f: typeof fetch,
  cfg: AzureConfig,
  bytes: Uint8Array,
  sleep: (ms: number) => Promise<void> = (ms) => new Promise((r) => setTimeout(r, ms)),
): Promise<AnalyzeResult> {
  const base = cfg.endpoint.replace(/\/+$/, '');
  const res = await f(
    `${base}/documentintelligence/documentModels/prebuilt-layout:analyze?api-version=${API_VERSION}&pages=1-30`,
    {
      method: 'POST',
      headers: { 'Ocp-Apim-Subscription-Key': cfg.key, 'Content-Type': 'application/json' },
      body: JSON.stringify({ base64Source: toBase64(bytes) }),
    },
  );
  if (res.status !== 202) {
    throw new Error(`azure analyze http ${res.status}: ${(await res.text()).slice(0, 300)}`);
  }
  const location = res.headers.get('Operation-Location');
  if (!location) throw new Error('azure: missing Operation-Location');

  for (let i = 0; i < 30; i++) {
    await sleep(2000);
    const poll = await f(location, { headers: { 'Ocp-Apim-Subscription-Key': cfg.key } });
    if (!poll.ok) throw new Error('azure poll http ' + poll.status);
    const body = await poll.json() as { status: string; analyzeResult?: AnalyzeResult };
    if (body.status === 'succeeded') return body.analyzeResult ?? {};
    if (body.status === 'failed') throw new Error('azure analyze failed');
  }
  throw new Error('azure analyze timeout');
}

export function toBase64(bytes: Uint8Array): string {
  let binary = '';
  const chunk = 0x8000;
  for (let i = 0; i < bytes.length; i += chunk) {
    binary += String.fromCharCode(...bytes.subarray(i, i + chunk));
  }
  return btoa(binary);
}
