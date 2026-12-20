import { afterEach, describe, expect, it, vi } from 'vitest';
import { fetchImageOfTheDay } from '../services/nasaApiService';

describe('fetchImageOfTheDay', () => {
  afterEach(() => vi.unstubAllGlobals());
  it('uses the backend route and parses the normalized NASA WP APOD payload', async () => {
    const fetch = vi.fn().mockResolvedValue(new Response(JSON.stringify({ date: '2026-12-20', title: 'Sky', explanation: 'A sky', media_type: 'image', url: 'https://science.nasa.gov/image-article/x/', hdurl: 'https://assets.science.nasa.gov/x.jpg', permalink: 'https://science.nasa.gov/image-article/x/' }), { status: 200 }));
    vi.stubGlobal('fetch', fetch);
    const result = await fetchImageOfTheDay(new Date('2026-12-20T12:00:00Z'));
    expect(fetch).toHaveBeenCalledWith('/api/nasa/apod?date=2026-12-20');
    expect(result.hdurl).toContain('assets.science.nasa.gov');
    expect(result.permalink).toContain('science.nasa.gov');
  });
  it('accepts video payloads and optional fields', async () => {
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue(new Response(JSON.stringify({ date: '2026-12-20', title: 'Video', explanation: 'A video', media_type: 'video', url: 'https://www.youtube.com/embed/example' }), { status: 200 })));
    const result = await fetchImageOfTheDay(new Date('2026-12-20T12:00:00Z'));
    expect(result.media_type).toBe('video');
    expect(result.hdurl).toBeUndefined();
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
