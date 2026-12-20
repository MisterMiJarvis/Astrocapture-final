import { afterEach, describe, expect, it, vi } from 'vitest';
import { fetchAstronomyData } from '../services/astronomyApiService';

describe('fetchAstronomyData', () => {
  afterEach(() => vi.unstubAllGlobals());
  it('calls only the same-origin backend without a credential', async () => {
    const fetch = vi.fn().mockResolvedValue(new Response(JSON.stringify({ astronomy: {} }), { status: 200 }));
    vi.stubGlobal('fetch', fetch);
    await fetchAstronomyData(43.7, 4.7, new Date('2026-12-20T12:00:00Z'));
    expect(fetch).toHaveBeenCalledWith('/api/astronomy?lat=43.7&lon=4.7&date=2026-12-20');
  });
});
