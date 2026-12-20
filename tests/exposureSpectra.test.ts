import { describe, expect, it } from 'vitest';
import { FILTER_SPECTRA, getBroadbandReferenceArea } from '../src/data/filterSpectra';
import { calculateExposure } from '../src/services/module5/exposureCalculator';

describe('exposure spectral regression', () => {
  it('loads real filter transmission curves and broadband reference', () => {
    expect(Object.keys(FILTER_SPECTRA).length).toBeGreaterThan(0);
    expect(getBroadbandReferenceArea()).toBeGreaterThan(0);
  });
  it('keeps exposure calculation finite with the restored spectra', () => {
    const result = calculateExposure({ aperture: 200, focalLength: 1000, pixelSize: 3.76, readNoise: 1.5, quantumEfficiency: 0.8, kFactor: 5, skyMagnitude: 20.5, filterTransmission: 0.9, isEmissionNebula: true, emissionWavelengthNm: 656.3 });
    expect(Number.isFinite(result.subExposureTime)).toBe(true);
    expect(result.subExposureTime).toBeGreaterThan(0);
  });
});
