// The user's access token scopes user_settings to their own row through RLS.
export async function allowsAi(request: Request): Promise<boolean> {
  try {
    const result = await fetch(
      Deno.env.get("SUPABASE_URL") + "/rest/v1/user_settings?select=allow_ai",
      {
        headers: {
          apikey: Deno.env.get("SUPABASE_ANON_KEY")!,
          Authorization: request.headers.get("Authorization") ?? "",
        },
      },
    );
    if (!result.ok) return false;
    const rows = await result.json();
    return rows.length === 1 && rows[0].allow_ai === true;
  } catch {
    return false;
  }
}
