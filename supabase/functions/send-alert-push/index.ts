// send-alert-push — yakın uyarılarını FCM ile telefonlara gönderir (Issue #73).
//
// Kim çağırır: Supabase zamanlayıcısı (pg_cron + pg_net), dakikada bir, POST ile.
// Kimlik: kullanıcı JWT'si yok; zamanlayıcı x-push-secret başlığında PUSH_CRON_SECRET'ı
// gönderir. Bu yüzden fonksiyon "JWT doğrulaması kapalı" yayımlanır ve sırrı kendisi
// denetler (docs/37 §3). Sır yanlışsa ya da tanımlı değilse hiçbir şey yapılmaz.
//
// Gereken secret'lar (Git'e GİRMEZ; Supabase > Edge Functions > Secrets):
//   FCM_SERVICE_ACCOUNT  Firebase servis hesabı JSON'unun tamamı
//   PUSH_CRON_SECRET     en az 32 karakterlik rastgele değer (zamanlayıcıyla aynı)
// Supabase'in kendiliğinden verdikleri: SUPABASE_URL ve SUPABASE_SECRET_KEYS
// (yoksa eski SUPABASE_SERVICE_ROLE_KEY).
//
// Yanıt: {"ayrilan":…, "gonderilen":…, "hatali":…, "gecersiz_token":…, …}
// "gonderilen" FCM'in kabul ettiği mesaj sayısıdır; telefonda göründüğünü kanıtlamaz.

import { servisHesabiniOku, sirEsitMi, turuCalistir } from "./gonderim.ts";

function yanit(durum: number, govde: Record<string, unknown>): Response {
  return new Response(JSON.stringify(govde), {
    status: durum,
    headers: { "Content-Type": "application/json; charset=utf-8" },
  });
}

function sunucuAnahtari(): string {
  const yeni = Deno.env.get("SUPABASE_SECRET_KEYS");
  if (yeni) {
    try {
      const anahtar = JSON.parse(yeni)?.default;
      if (typeof anahtar === "string" && anahtar !== "") return anahtar;
    } catch {
      // eski anahtara düş
    }
  }
  const eski = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (eski) return eski;
  throw new Error(
    "sunucu_anahtari_yok: SUPABASE_SECRET_KEYS / SUPABASE_SERVICE_ROLE_KEY yok",
  );
}

Deno.serve(async (istek: Request) => {
  if (istek.method !== "POST") {
    return yanit(405, { hata: "yalnizca_post" });
  }

  const sir = Deno.env.get("PUSH_CRON_SECRET") ?? "";
  if (sir.length < 32) {
    console.error(
      "yapilandirma_eksik: PUSH_CRON_SECRET tanımlı değil ya da 32 karakterden kısa",
    );
    return yanit(500, { hata: "yapilandirma_eksik" });
  }
  if (!sirEsitMi(istek.headers.get("x-push-secret"), sir)) {
    return yanit(401, { hata: "yetkisiz" });
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    if (!supabaseUrl) throw new Error("supabase_url_yok");
    const ozet = await turuCalistir({
      supabase: { url: supabaseUrl, sunucuAnahtari: sunucuAnahtari() },
      hesap: servisHesabiniOku(Deno.env.get("FCM_SERVICE_ACCOUNT")),
      fetchFn: fetch,
    });
    // Günlüğe yalnızca sayılar yazılır (token, hasta bilgisi yok).
    console.log(`tur_bitti ${JSON.stringify(ozet)}`);
    return yanit(200, { ...ozet });
  } catch (e) {
    const mesaj = e instanceof Error ? e.message : String(e);
    console.error(`tur_hatasi ${mesaj}`);
    return yanit(500, { hata: mesaj.split(":")[0] });
  }
});
