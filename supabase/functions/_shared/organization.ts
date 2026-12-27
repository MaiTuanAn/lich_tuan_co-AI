import { corsHeaders } from "./cors.ts";
export type Row = Record<string, any>;
const uuid = /^[a-f\d]{8}-(?:[a-f\d]{4}-){3}[a-f\d]{12}$/i;
const hits = new Map<string, number[]>();
export function validDay(day: string) {
  return /^\d{4}-\d\d-\d\d$/.test(day) && Number.isFinite(Date.parse(day)) &&
    new Date(day).toISOString().slice(0, 10) === day;
}
function json(body: unknown, status = 200) {
  return Response.json(body, { status, headers: corsHeaders });
}
export function serve(
  importing: boolean,
  handle: (
    input: Row,
    fields: Row[],
    get: (path: string) => Promise<Row[]>,
    week: Row | undefined,
    ai: boolean,
  ) => Promise<Row>,
) {
  Deno.serve(async (req) => {
    if (req.method === "OPTIONS") {
      return new Response(null, { headers: corsHeaders });
    }
    if (req.method !== "POST") return json({}, 405);
    try {
      const base = Deno.env.get("SUPABASE_URL")!;
      const headers = {
        apikey: Deno.env.get("SUPABASE_ANON_KEY")!,
        Authorization: req.headers.get("Authorization") ?? "",
      };
      const auth = await fetch(base + "/auth/v1/user", { headers });
      if (!auth.ok) return json({}, 401);
      const user = await auth.json();
      if (user.is_anonymous !== false || !uuid.test(user.id)) {
        return json({}, 403);
      }
      const now = Date.now();
      const recent = (hits.get(user.id) ?? []).filter((t) => now - t < 600000);
      if (recent.length >= 20) return json({}, 429);
      hits.set(user.id, [...recent, now]);
      const raw = await req.text();
      if (raw.length > (importing ? 5600000 : 50000)) return json({}, 413);
      const input = JSON.parse(raw);
      const design = importing && input.mode === "template";
      if (!design && raw.length > 50000) return json({}, 413);
      const { org, start_date, template_id } = input;
      if (
        !uuid.test(org) ||
        (!design && (!uuid.test(template_id) || !validDay(start_date) ||
          new Date(start_date).getUTCDay() !== 1))
      ) return json({}, 400);
      async function get(path: string) {
        const res = await fetch(base + "/rest/v1/" + path, { headers });
        if (!res.ok) throw Error("read");
        return await res.json() as Row[];
      }
      const member = (await get(
        "organization_members?select=role&organization_id=eq." + org +
          "&user_id=eq." + user.id,
      ))[0];
      if (
        !member || design && member.role !== "admin" ||
        importing && !["editor", "admin"].includes(member.role)
      ) {
        return json({}, 403);
      }
      const settings =
        (await get("organizations?select=allow_ai&id=eq." + org))[0];
      if (!settings) return json({}, 403);
      if (importing && !settings.allow_ai) {
        return json({ error: "AI disabled" }, 409);
      }
      let result: Row;
      if (design) {
        result = await handle(input, [], get, undefined, true);
      } else {
        const week = (await get(
          "organization_weeks?organization_id=eq." + org + "&start_date=eq." +
            start_date,
        ))[0];
        if (week && week.template_id !== template_id) return json({}, 409);
        const template = (await get(
          "calendar_templates?select=status,template_fields(*)&organization_id=eq." +
            org + "&id=eq." + template_id,
        ))[0];
        if (!template || !week && template.status !== "published") {
          return json({}, 403);
        }
        result = await handle(
          input,
          template.template_fields,
          get,
          week,
          settings.allow_ai,
        );
      }
      if (
        !(await get(
          "organization_members?select=role&organization_id=eq." + org +
            "&user_id=eq." + user.id,
        )).some((x) => x.role === member.role)
      ) return json({}, 403);
      return json(result);
    } catch {
      return json({ error: "Request failed" }, 502);
    }
  });
}
export async function gemini(prompt: string, pdf?: string) {
  const key = Deno.env.get("GEMINI_API_KEY");
  if (!key) throw Error("AI disabled");
  for (
    const model of new Set([
      Deno.env.get("GEMINI_MODEL") ?? "gemini-3.5-flash-lite",
      Deno.env.get("GEMINI_FALLBACK_MODEL") ?? "gemini-2.5-flash-lite",
    ])
  ) {
    const res = await fetch(
      "https://generativelanguage.googleapis.com/v1beta/interactions",
      {
        method: "POST",
        headers: { "Content-Type": "application/json", "x-goog-api-key": key },
        signal: AbortSignal.timeout(20000),
        body: JSON.stringify({
          model,
          store: false,
          input: pdf
            ? [{ type: "document", mime_type: "application/pdf", data: pdf }, {
              type: "text",
              text: prompt,
            }]
            : prompt,
          response_format: { type: "text", mime_type: "application/json" },
        }),
      },
    );
    if (!res.ok) continue;
    const body = await res.text();
    if (body.length > 100000) throw Error("Oversized");
    const output = JSON.parse(body).steps?.findLast((x: Row) =>
      x.type === "model_output"
    );
    const text = output?.content.filter((x: Row) => x.type === "text").map((
      x: Row,
    ) => x.text).join("");
    if (text && text.length <= 24000) return JSON.parse(text);
  }
  throw Error("Unavailable");
}
export function metadata(fields: Row[]) {
  return fields.map((
    { field_key, field_label, field_type, excel_aliases, options },
  ) => ({ field_key, field_label, field_type, excel_aliases, options }));
}
