import { createRequestId } from './request-id';

describe('createRequestId', () => {
  afterEach(() => jest.restoreAllMocks());

  it('works on a plain HTTP page, where the browser has no crypto.randomUUID', () => {
    jest.replaceProperty(globalThis, 'crypto', {
      getRandomValues: crypto.getRandomValues.bind(crypto),
    } as Crypto);

    expect(createRequestId()).toMatch(/^[0-9a-f]{32}$/);
  });

  it('returns a different ID every time', () => {
    const ids = Array.from({ length: 1000 }, () => createRequestId());

    expect(new Set(ids).size).toBe(1000);
  });
});
