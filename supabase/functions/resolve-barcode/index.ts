import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

serve(async (req) => {
  try {
    const { upc } = await req.json();
    if (!upc || typeof upc !== "string") {
      return new Response(JSON.stringify({ candidates: [] }), {
        headers: { "Content-Type": "application/json" },
      });
    }

    const supabase = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    );

    const { data: barcode } = await supabase
      .from("barcodes")
      .select("cigar_id, product_label, cigars(*)")
      .eq("upc", upc.trim())
      .maybeSingle();

    if (barcode?.cigars) {
      return new Response(
        JSON.stringify({
          candidates: [{
            cigar: barcode.cigars,
            score: 1,
            reason: "Barcode match",
          }],
        }),
        { headers: { "Content-Type": "application/json" } },
      );
    }

    // Optional ShopSavvy enrichment when UPC unknown locally
    const shopKey = Deno.env.get("SHOPSAVVY_API_KEY");
    if (shopKey) {
      const res = await fetch(
        `https://api.shopsavvy.com/v1/products?ids=${encodeURIComponent(upc)}`,
        { headers: { Authorization: `Bearer ${shopKey}` } },
      );
      if (res.ok) {
        const json = await res.json();
        return new Response(
          JSON.stringify({
            candidates: [],
            enrichment: json,
            reason: "UPC enrichment — map manually into catalog",
          }),
          { headers: { "Content-Type": "application/json" } },
        );
      }
    }

    return new Response(JSON.stringify({ candidates: [] }), {
      headers: { "Content-Type": "application/json" },
    });
  } catch (err) {
    return new Response(JSON.stringify({ error: String(err), candidates: [] }), {
      status: 200,
      headers: { "Content-Type": "application/json" },
    });
  }
});
