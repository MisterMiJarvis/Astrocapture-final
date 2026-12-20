// ============================================================================
// FILTER SPECTRA — Real transmission data for astro filters
// ============================================================================
// Data files are imported as raw strings via Vite's ?raw suffix.
// Format: two space-separated columns per line: wavelength(nm) transmission(%)
// ============================================================================

import antliaTribandRaw from './spectral/Antlia_Triband_RGB_Ultra_II.txt?raw';
import optolongLUltimateRaw from './spectral/Optolong_L_Ultimate.txt?raw';
import zwoUvIrCutRaw from './spectral/ZWO_UV_IR_Cut.txt?raw';

export interface TransmissionPoint {
  wavelength: number;     // nm
  transmission: number;    // 0-100 (percentage)
}

/** Parse a spectral data text file into { wavelength, transmission } points. */
function parseSpectralData(raw: string): TransmissionPoint[] {
  const lines = raw.trim().split('\n');
  const points: TransmissionPoint[] = [];
  for (const line of lines) {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith('#') || trimmed.startsWith('//')) continue;
    const parts = trimmed.split(/\s+/);
    if (parts.length < 2) continue;
    const wavelength = parseFloat(parts[0]);
    const transmission = parseFloat(parts[1]);
    if (!isNaN(wavelength) && !isNaN(transmission)) {
      points.push({ wavelength, transmission });
    }
  }
  // Sort by wavelength ascending
  points.sort((a, b) => a.wavelength - b.wavelength);
  return points;
}

/** Parsed transmission data keyed by filter ID. */
export const FILTER_SPECTRA: Record<string, TransmissionPoint[]> = {
  filter_antlia_triband: parseSpectralData(antliaTribandRaw),
  filter_l_ultimate: parseSpectralData(optolongLUltimateRaw),
  filter_uv_ir_cut: parseSpectralData(zwoUvIrCutRaw),
};

/**
 * Get transmission data for a filter by ID.
 * Returns undefined if no real spectral data is available.
 */
export function getTransmissionData(filterId: string): TransmissionPoint[] | undefined {
  return FILTER_SPECTRA[filterId];
}

/**
 * Calculate the integrated transmission (area under the curve) for a filter.
 * Uses trapezoidal integration over the wavelength range.
 * Returns the area in units of nm·% (nm × percentage).
 */
export function getIntegratedTransmission(filterId: string): number | undefined {
  const data = FILTER_SPECTRA[filterId];
  if (!data || data.length < 2) return undefined;

  let area = 0;
  for (let i = 1; i < data.length; i++) {
    const dw = data[i].wavelength - data[i - 1].wavelength;
    const avgT = (data[i].transmission + data[i - 1].transmission) / 2;
    area += dw * avgT;
  }
  return area;
}

/**
 * Get the integrated transmission for the UV/IR Cut broadband reference.
 * Used as the baseline for calculating exposure factors.
 */
export function getBroadbandReferenceArea(): number {
  const area = getIntegratedTransmission('filter_uv_ir_cut');
  return area ?? 20000; // fallback: ~300nm × ~97% ≈ 29100, but use actual
}