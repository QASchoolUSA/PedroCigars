import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

serve(async (_req) => {
  const supabase = createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
  );

  const { data, error } = await supabase
    .from("leaderboard_snapshots")
    .select("*")
    .order("total_value_cents", { ascending: false })
    .limit(50);

  if (error) {
    return new Response(JSON.stringify({ entries: [], error: error.message }), {
      headers: { "Content-Type": "application/json" },
    });
  }

  const entries = (data ?? []).map((row, index) => ({
    id: row.user_id,
    rank: index + 1,
    displayName: row.is_anonymous ? "Anonymous Collector" : row.display_name,
    totalValueCents: row.total_value_cents,
    stickCount: row.stick_count,
    isAnonymous: row.is_anonymous,
  }));

  return new Response(JSON.stringify({ entries }), {
    headers: { "Content-Type": "application/json" },
  });
});
