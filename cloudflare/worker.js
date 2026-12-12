const UPSTREAM_ORIGIN = 'https://famora-api.onrender.com';

export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    if (url.pathname === '/api' || url.pathname.startsWith('/api/')) {
      const upstreamUrl = `${UPSTREAM_ORIGIN}${url.pathname}${url.search}`;
      const headers = new Headers(request.headers);
      headers.set('X-Forwarded-Host', url.host);
      headers.set('X-Forwarded-Proto', url.protocol.replace(':', ''));
      headers.delete('host');

      const init = {
        method: request.method,
        headers,
        redirect: 'manual',
      };
      if (request.method !== 'GET' && request.method !== 'HEAD' && request.body) {
        init.body = request.body;
      }

      const upstreamResp = await fetch(upstreamUrl, init);
      return new Response(upstreamResp.body, {
        status: upstreamResp.status,
        statusText: upstreamResp.statusText,
        headers: new Headers(upstreamResp.headers),
      });
    }

    return env.ASSETS.fetch(request);
  },
};
