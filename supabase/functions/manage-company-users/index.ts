Deno.serve(() =>
  Response.json({ error: "endpoint_retired" }, {
    status: 410,
    headers: { "cache-control": "no-store" },
  })
);
