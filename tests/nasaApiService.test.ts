import { afterEach, describe, expect, it, vi } from 'vitest';
import { fetchImageOfTheDay } from '../services/nasaApiService';

describe('fetchImageOfTheDay', () => {
  afterEach(() => vi.unstubAllGlobals());
  it('uses the backend route and parses valid APOD JSON', async () => {
    const fetch = vi.fn().mockResolvedValue(new Response(JSON.stringify({ date: '2026-12-20', title: 'Sky', explanation: 'A sky', media_type: 'image', service_version: 'v1', url: 'https://example.test/a.jpg' }), { status: 200 }));
    vi.stubGlobal('fetch', fetch);
    const result = await fetchImageOfTheDay(new Date('2026-12-20T12:00:00Z'));
    expect(fetch).toHaveBeenCalledWith('/api/nasa/apod?date=2026-12-20');
    expect(result.title).toBe('Sky');
  });
  it('rejects invalid JSON and unexpected payloads', async () => {
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue(new Response('oops', { status: 200 })));
    await expect(fetchImageOfTheDay(new Date())).rejects.toThrow('invalid JSON');
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue(new Response('{}', { status: 200 })));
    await expect(fetchImageOfTheDay(new Date())).rejects.toThrow('unexpected response');
  });
  it('reports a clean external-service outage', async () => {
    vi.stubGlobal('fetch', vi.fn().mockRejectedValue(new Error('network down')));
    await expect(fetchImageOfTheDay(new Date('2026-12-20T12:00:00Z'))).rejects.toThrow('temporarily unavailable');
  });
  it('rejects invalid dates before making a request', async () => {
    const fetch = vi.fn(); vi.stubGlobal('fetch', fetch);
    await expect(fetchImageOfTheDay(new Date('invalid'))).rejects.toThrow('Invalid APOD date');
    expect(fetch).not.toHaveBeenCalled();
  });
});
