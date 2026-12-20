/** Calls the server-side Gemini endpoint; no provider credentials are bundled in the browser. */
export const generateGearSpecs = async (gearName: string): Promise<string> => {
  const response = await fetch('/api/ai/gear-specs', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ gearName }),
  });
  const payload = await response.json().catch(() => null) as { specs?: unknown; error?: unknown } | null;
  if (!response.ok) {
    throw new Error(typeof payload?.error === 'string' ? payload.error : 'AI service is unavailable.');
  }
  if (typeof payload?.specs !== 'string') throw new Error('AI service returned an invalid response.');
  return payload.specs;
};
