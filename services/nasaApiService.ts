import { APOD } from '../types';

const API_URL = '/api/nasa/apod';

/** Retrieves APOD through our backend so the NASA credential never enters the browser bundle. */
export const fetchImageOfTheDay = async (date: Date): Promise<APOD> => {
    if (Number.isNaN(date.getTime())) throw new Error('Invalid APOD date.');
    const dateString = date.toISOString().slice(0, 10);
    let response: Response;
    try { response = await fetch(`${API_URL}?date=${encodeURIComponent(dateString)}`); }
    catch { throw new Error('NASA APOD service is temporarily unavailable.'); }
    let payload: unknown;
    try {
        payload = await response.json();
    } catch {
        throw new Error('NASA APOD service returned invalid JSON.');
    }
    if (!response.ok) {
        const message = payload && typeof payload === 'object' && 'error' in payload && typeof payload.error === 'string'
            ? payload.error : 'Failed to fetch NASA Image of the Day.';
        throw new Error(message);
    }
    if (!payload || typeof payload !== 'object') throw new Error('NASA APOD service returned invalid data.');
    const data = payload as Partial<APOD>;
    if (typeof data.date !== 'string' || typeof data.title !== 'string' ||
        typeof data.explanation !== 'string' || (data.media_type !== 'image' && data.media_type !== 'video') ||
        typeof data.url !== 'string' || (data.permalink != null && typeof data.permalink !== 'string') ||
        (data.hdurl != null && typeof data.hdurl !== 'string')) {
        throw new Error('NASA APOD service returned an unexpected response.');
    }
    return data as APOD;
};
