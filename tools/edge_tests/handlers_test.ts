// Real entry modules and Supabase SDK, isolated HTTP fixtures, no network access.
type Handler = (request: Request) => Response | Promise<Response>;
const handlers: Handler[] = [];
const serve = Deno.serve;
try {
  Deno.serve = ((handler: Handler) => {
    handlers.push(handler);
    return {};
  }) as typeof Deno.serve;
  await import("../../supabase/functions/account-deletion/index.ts");
  await import("../../supabase/functions/finalize-account-deletions/index.ts");
} finally {
  Deno.serve = serve;
}
const [requestDeletion, finalize] = handlers;
const secret = "test-only-finalizer-secret-not-for-deployment";
const uid = "e9000000-0000-0000-0000-000000000001";
const variables = [
  "SUPABASE_URL",
  "SUPABASE_ANON_KEY",
  "SUPABASE_SERVICE_ROLE_KEY",
  "ACCOUNT_DELETION_FINALIZER_SECRET",
];
function assert(condition: unknown, message: string): asserts condition {
  if (!condition) throw new Error(message);
}
async function isolated(run: () => Promise<void>) {
  const values = variables.map((name) => Deno.env.get(name));
  const fetch = globalThis.fetch;
  try {
    variables.forEach((name) => Deno.env.delete(name));
    // No test may contact Auth, a deployed RPC, or a real account.
    globalThis.fetch = () =>
      Promise.reject(new Error("Unexpected network call"));
    await run();
  } finally {
    variables.forEach((name, i) =>
      values[i] === undefined
        ? Deno.env.delete(name)
        : Deno.env.set(name, values[i]!)
    );
    globalThis.fetch = fetch;
  }
}
function configure() {
  Deno.env.set("SUPABASE_URL", "https://isolated.example.test");
  Deno.env.set("SUPABASE_ANON_KEY", "test-public-placeholder");
  Deno.env.set("SUPABASE_SERVICE_ROLE_KEY", "test-server-placeholder");
  Deno.env.set("ACCOUNT_DELETION_FINALIZER_SECRET", secret);
}
const json = (value: unknown, status = 200) =>
  Promise.resolve(Response.json(value, { status }));
const post = (
  path: string,
  headers: Record<string, string> = {},
  body: unknown = {},
) =>
  new Request("https://isolated.example.test/" + path, {
    method: "POST",
    headers: { "Content-Type": "application/json", ...headers },
    body: JSON.stringify(body),
  });

Deno.test("entry handlers expose only POST and request CORS; missing setup fails honestly", () =>
  isolated(async () => {
    assert(
      (await requestDeletion(new Request("https://isolated.example.test")))
        .status === 405,
      "request method must be POST",
    );
    assert(
      (await finalize(new Request("https://isolated.example.test"))).status ===
        405,
      "finalizer method must be POST",
    );
    const options = await requestDeletion(
      new Request("https://isolated.example.test", { method: "OPTIONS" }),
    );
    assert(
      options.headers.get("Access-Control-Allow-Methods") === "POST, OPTIONS",
      "CORS must allow request flow",
    );
    assert(
      (await requestDeletion(post("request"))).status === 503,
      "missing setup must never claim success",
    );
  }));

Deno.test("finalizer rejects missing/wrong secrets and confirms only an empty mocked batch", () =>
  isolated(async () => {
    configure();
    assert(
      (await finalize(post("finalize"))).status === 401,
      "secret required",
    );
    assert(
      (await finalize(post("finalize", { "x-finalizer-secret": "incorrect" })))
        .status === 401,
      "wrong secret rejected",
    );
    let calls = 0;
    globalThis.fetch = (input) => {
      const url = new URL(String(input));
      assert(
        url.pathname === "/rest/v1/rpc/list_due_account_deletions",
        "empty batch must not contact Auth",
      );
      calls++;
      return json([]);
    };
    const response = await finalize(
      post("finalize", { "x-finalizer-secret": secret }),
    );
    const result = await response.json();
    assert(
      response.status === 200 && calls === 1,
      "authenticated empty invocation succeeds",
    );
    assert(
      result.completed === 0 && result.deferred === 0 && result.failed === 0,
      "empty batch is not a deletion",
    );
  }));

Deno.test("deletion adapter reauthenticates the JWT user, discards temporary session, and ignores client identity", () =>
  isolated(async () => {
    configure();
    const calls: string[] = [];
    const user = {
      id: uid,
      email: "fixture@example.test",
      aud: "authenticated",
      app_metadata: {},
      user_metadata: {},
      created_at: "2030-01-01T00:00:00Z",
    };
    globalThis.fetch = (input, init) => {
      const url = new URL(String(input));
      calls.push(url.pathname);
      if (url.pathname === "/auth/v1/user") return json(user);
      if (url.pathname === "/auth/v1/token") {
        const body = JSON.parse(String(init?.body));
        assert(
          body.email === user.email && body.password === "test-only-password",
          "verify server identity and supplied password",
        );
        const token = [
          btoa("{}"),
          btoa(JSON.stringify({ sub: uid, exp: 4102444800 })),
          "test",
        ].join(".");
        return json({
          user,
          access_token: token,
          refresh_token: "test-only-refresh",
          token_type: "bearer",
          expires_in: 3600,
        });
      }
      if (url.pathname === "/auth/v1/logout") return json({});
      assert(
        url.pathname === "/rest/v1/rpc/request_account_deletion",
        "unexpected request",
      );
      assert(
        JSON.parse(String(init?.body)).p_user_id === uid,
        "RPC uses verified ID",
      );
      return json({ status: "pending", role: "caregiver" });
    };
    const response = await requestDeletion(
      post("request", { Authorization: "Bearer test-only-session" }, {
        password: "test-only-password",
        confirmation: "DELETE",
        user_id: "another-account",
        role: "patient",
        delete_after: "1900-01-01",
      }),
    );
    assert(
      response.status === 200 && (await response.json()).status === "pending",
      "only confirmed request returns pending",
    );
    assert(
      calls.join(",") ===
        "/auth/v1/user,/auth/v1/token,/auth/v1/logout,/rest/v1/rpc/request_account_deletion",
      "verify -> reauthenticate -> temporary signout -> RPC ordering",
    );
  }));

Deno.test("failed database cleanup returns retryable failure without any Auth deletion", () =>
  isolated(async () => {
    configure();
    globalThis.fetch = (input) => {
      const path = new URL(String(input)).pathname;
      if (path.endsWith("/list_due_account_deletions")) {
        return json([{ user_id: uid, request_id: uid }]);
      }
      if (path.endsWith("/prepare_account_finalization")) {
        return json({ code: "P0001", message: "Fixture cleanup failure" }, 400);
      }
      assert(
        path.endsWith("/record_account_deletion_failure"),
        "failed preparation must not contact Auth",
      );
      return json(null);
    };
    const response = await finalize(
      post("finalize", { "x-finalizer-secret": secret }),
    );
    const result = await response.json();
    assert(
      response.status === 503 && result.failed === 1 && result.completed === 0,
      "failure remains pending, never completed",
    );
  }));
