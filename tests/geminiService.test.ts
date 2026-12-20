import { afterEach, describe, expect, it, vi } from 'vitest';
import { generateGearSpecs } from '../services/geminiService';

describe('server-side Gear Specs client', () => {
  afterEach(() => vi.unstubAllGlobals());
  it('sends the gear name to the backend without credentials', async () => {
    const fetch = vi.fn().mockResolvedValue(new Response(JSON.stringify({ specs: 'Aperture: 80 mm' }), { status: 200 }));
    vi.stubGlobal('fetch', fetch);
    await expect(generateGearSpecs('Telescope')).resolves.toBe('Aperture: 80 mm');
    expect(fetch).toHaveBeenCalledWith('/api/ai/gear-specs', expect.objectContaining({ method: 'POST', body: JSON.stringify({ gearName: 'Telescope' }) }));
  });
  it('surfaces an unavailable backend cleanly', async () => {
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue(new Response(JSON.stringify({ error: 'AI service is not configured.' }), { status: 503 })));
    await expect(generateGearSpecs('Telescope')).rejects.toThrow('not configured');
  });
});
