import { afterEach, describe, expect, it, vi } from 'vitest';
import { generateGearSpecs, generateObjectDescription } from '../services/geminiService';

describe('AI optional service', () => {
  afterEach(() => { delete process.env.API_KEY; delete process.env.GEMINI_API_KEY; vi.resetModules(); });
  it('does not initialize the SDK and returns a fallback when no key is configured', async () => {
    delete process.env.API_KEY; delete process.env.GEMINI_API_KEY;
    const { generateGearSpecs: gear, generateObjectDescription: describeObject } = await import('../services/geminiService');
    expect(await gear('Telescope')).toMatch(/unavailable/i);
    expect(await describeObject('M31')).toMatch(/unavailable/i);
  });
});
