// Yakın uyarılarını FCM ile gönderen iş mantığı (Issue #73, docs/37).
//
// Bu dosya ağ çağrılarını dışarıdan verilen `fetch` ile yapar; böylece testler
// (gonderim_test.ts) Google'a ya da Supabase'e gitmeden çalışır. Sunucuya giriş
// noktası index.ts'tir.
//
// Akış: (1) Google'dan erişim bileti al → (2) claim_alert_pushes ile
// gönderilecekleri ayır (yakın izni orada yeniden denetlenir) → (3) her satırı
// FCM HTTP v1'e gönder → (4) sonucu finish_alert_push ile yaz.
// Bilet alınamazsa hiçbir satır ayrılmaz (deneme hakkı boşa harcanmaz).
//
// Gizlilik: bildirim metninde ilaç adı, hasta adı ya da doz bilgisi YOKTUR
// (docs/28 §4: kilit ekranında ilaç adı gösterilmez). Ayrıntıyı yakın, uygulamayı
// açıp giriş yapınca görür. Günlüklere token ve hasta bilgisi yazılmaz.

export const FCM_KAPSAMI = "https://www.googleapis.com/auth/firebase.messaging";
export const FCM_KOKU = "https://fcm.googleapis.com";
export const ANDROID_KANALI = "yakin_uyarilari";
export const VARSAYILAN_LIMIT = 50;
/** Supabase ücretsiz planda Edge Function 150 saniyede kesilir. Bu süreden sonra yeni
 *  gönderim başlatılmaz: son istek (≤ 10 sn) ve sonucun yazılması (≤ 10 sn) sığar. */
export const SURE_SINIRI_MS = 100_000;
const ISTEK_SURESI_MS = 10_000;

export type FetchFn = typeof fetch;

// ---------------------------------------------------------------------------
// Servis hesabı (Firebase'den indirilen JSON) ve erişim bileti
// ---------------------------------------------------------------------------
export interface ServisHesabi {
  project_id: string;
  client_email: string;
  private_key: string;
  token_uri: string;
}

/** FCM_SERVICE_ACCOUNT secret'ını okur; eksik alan varsa açık bir hata verir. */
export function servisHesabiniOku(ham: string | undefined): ServisHesabi {
  if (!ham || ham.trim() === "") {
    throw new Error(
      "servis_hesabi_yok: FCM_SERVICE_ACCOUNT secret'ı tanımlı değil",
    );
  }
  let veri: Record<string, unknown>;
  try {
    veri = JSON.parse(ham);
  } catch {
    throw new Error(
      "servis_hesabi_bozuk: FCM_SERVICE_ACCOUNT geçerli bir JSON değil",
    );
  }
  const eksik = ["project_id", "client_email", "private_key", "token_uri"]
    .filter((alan) => typeof veri[alan] !== "string" || (veri[alan] as string).trim() === "");
  if (eksik.length > 0) {
    throw new Error(`servis_hesabi_eksik: ${eksik.join(", ")} alanı yok`);
  }
  if (veri.type !== undefined && veri.type !== "service_account") {
    throw new Error(
      "servis_hesabi_turu: JSON bir service account anahtarı değil",
    );
  }
  return {
    project_id: veri.project_id as string,
    client_email: veri.client_email as string,
    private_key: veri.private_key as string,
    token_uri: veri.token_uri as string,
  };
}

function base64Url(veri: Uint8Array | string): string {
  const bayt = typeof veri === "string" ? new TextEncoder().encode(veri) : veri;
  let ikili = "";
  for (const b of bayt) ikili += String.fromCharCode(b);
  return btoa(ikili).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function pemdenDer(pem: string): ArrayBuffer {
  const govde = pem
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\s+/g, "");
  const ikili = atob(govde);
  const tampon = new ArrayBuffer(ikili.length);
  const bayt = new Uint8Array(tampon);
  for (let i = 0; i < ikili.length; i++) bayt[i] = ikili.charCodeAt(i);
  return tampon;
}

/** Google OAuth için RS256 imzalı, 1 saatlik JWT üretir. */
export async function imzaliJwt(
  hesap: ServisHesabi,
  simdiSn: number,
): Promise<string> {
  const baslik = base64Url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const icerik = base64Url(JSON.stringify({
    iss: hesap.client_email,
    scope: FCM_KAPSAMI,
    aud: hesap.token_uri,
    iat: simdiSn,
    exp: simdiSn + 3600,
  }));
  const anahtar = await crypto.subtle.importKey(
    "pkcs8",
    pemdenDer(hesap.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const imza = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    anahtar,
    new TextEncoder().encode(`${baslik}.${icerik}`),
  );
  return `${baslik}.${icerik}.${base64Url(new Uint8Array(imza))}`;
}

/** JWT'yi Google'a verip FCM'e gönderme izni olan kısa ömürlü erişim biletini alır. */
export async function erisimBiletiAl(
  hesap: ServisHesabi,
  fetchFn: FetchFn,
  simdiSn = Math.floor(Date.now() / 1000),
): Promise<string> {
  let jwt: string;
  try {
    jwt = await imzaliJwt(hesap, simdiSn);
  } catch {
    throw new Error("bilet_alinamadi: private_key okunamadı (servis hesabı JSON'unu kontrol edin)");
  }
  let yanit: Response;
  try {
    yanit = await fetchFn(hesap.token_uri, {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
        assertion: jwt,
      }),
      signal: AbortSignal.timeout(ISTEK_SURESI_MS),
    });
  } catch (e) {
    throw new Error(`bilet_alinamadi: ag_hatasi ${e instanceof Error ? e.name : ""}`.trim());
  }
  const govde = await yanit.json().catch(() => ({}));
  if (!yanit.ok || typeof govde.access_token !== "string") {
    // Google'ın hata kodu (ör. invalid_grant) yazılır; anahtarın kendisi asla yazılmaz.
    throw new Error(
      `bilet_alinamadi: HTTP ${yanit.status} ${govde.error ?? ""}`.trim(),
    );
  }
  return govde.access_token;
}

// ---------------------------------------------------------------------------
// Bildirim içeriği
// ---------------------------------------------------------------------------
export interface Gonderim {
  delivery_id: string;
  alert_id: string;
  patient_id: string;
  kind: string;
  token: string;
  attempts: number;
}

const BASLIK = "Yakın uyarısı (DEMO)";
const METINLER: Record<string, string> = {
  major_interaction:
    "DEMO · Takip ettiğiniz kişi için yeni bir etkileşim kaydı var. Ayrıntı için uygulamayı açın.",
  unconfirmed_dose:
    "DEMO · Takip ettiğiniz kişinin bir doz onayı kaydedilmedi. Ayrıntı için uygulamayı açın.",
};
const GENEL_METIN = "DEMO · Yeni bir yakın uyarınız var. Ayrıntı için uygulamayı açın.";

/** FCM HTTP v1 gövdesi. notification: uygulama arka plandayken Android gösterir;
 *  data: uygulama her durumda okur (ön planda bildirimi uygulama gösterir). */
export function fcmMesaji(g: Gonderim) {
  return {
    message: {
      token: g.token,
      notification: { title: BASLIK, body: METINLER[g.kind] ?? GENEL_METIN },
      data: {
        tur: "yakin_uyarisi",
        alert_id: g.alert_id,
        patient_id: g.patient_id,
        kind: g.kind,
      },
      android: {
        priority: "HIGH",
        notification: {
          channel_id: ANDROID_KANALI,
          // Aynı uyarı aynı telefona iki kez ulaşırsa ikinci bildirim birincinin
          // yerine geçer, alt alta iki bildirim çıkmaz.
          tag: g.alert_id,
          visibility: "PRIVATE",
        },
      },
    },
  };
}

// ---------------------------------------------------------------------------
// FCM yanıtını sınıflandırma
// ---------------------------------------------------------------------------
export type Sonuc =
  | { durum: "sent"; mesajAdi: string }
  | { durum: "failed"; hata: string; durdur: boolean }
  | { durum: "invalid_token"; hata: string };

/**
 * FCM yanıtını üç sonuca ayırır (https://firebase.google.com/docs/cloud-messaging/error-codes):
 *  - 200                          → sent
 *  - UNREGISTERED (404)           → invalid_token: uygulama silinmiş / token yenilenmiş
 *  - SENDER_ID_MISMATCH (403)     → invalid_token: token başka Firebase projesinin
 *  - INVALID_ARGUMENT (400)       → failed, token SİLİNMEZ: hata mesajımızın biçiminde de
 *                                   olabilir; silersek bir yazım hatası bütün token'ları siler
 *  - 401 / diğer 403              → failed + durdur: kimlik/izin sorunu, geri kalanını boşa denemeyiz
 *  - 429 / 5xx / diğerleri        → failed: geçici, bir sonraki turda yeniden denenir
 */
export function sonucuSiniflandir(httpDurum: number, govde: unknown): Sonuc {
  const g = (govde ?? {}) as Record<string, unknown>;
  if (httpDurum >= 200 && httpDurum < 300) {
    if (typeof g.name === "string" && g.name !== "") {
      return { durum: "sent", mesajAdi: g.name };
    }
    return {
      durum: "failed",
      hata: "beklenmeyen_yanit: mesaj adı yok",
      durdur: false,
    };
  }
  const hata = (g.error ?? {}) as Record<string, unknown>;
  const ayrinti = Array.isArray(hata.details) ? hata.details as Record<string, unknown>[] : [];
  const fcmKodu = ayrinti.find((d) => typeof d?.errorCode === "string")
    ?.errorCode as
      | string
      | undefined;
  const kod = fcmKodu ??
    (typeof hata.status === "string" ? hata.status : `HTTP_${httpDurum}`);
  const mesaj = typeof hata.message === "string" ? hata.message.slice(0, 200) : "";
  const metin = mesaj ? `${kod}: ${mesaj}` : kod;

  if (kod === "UNREGISTERED" || kod === "SENDER_ID_MISMATCH") {
    return { durum: "invalid_token", hata: metin };
  }
  if (
    httpDurum === 401 || (httpDurum === 403 && kod !== "SENDER_ID_MISMATCH")
  ) {
    return { durum: "failed", hata: metin, durdur: true };
  }
  return { durum: "failed", hata: metin, durdur: false };
}

// ---------------------------------------------------------------------------
// Supabase (PostgREST) çağrıları
// ---------------------------------------------------------------------------
export interface SupabaseAyari {
  url: string;
  /** Yeni sistem gizli anahtarı (sb_secret_…) ya da eski service_role JWT'si. */
  sunucuAnahtari: string;
}

function supabaseBasliklari(ayar: SupabaseAyari): Record<string, string> {
  const basliklar: Record<string, string> = {
    "Content-Type": "application/json",
    apikey: ayar.sunucuAnahtari,
  };
  // Yeni anahtarlar JWT değildir; yalnızca apikey başlığında gider. Eski
  // service_role anahtarı JWT'dir; Authorization başlığında da gönderilir.
  if (!ayar.sunucuAnahtari.startsWith("sb_")) {
    basliklar.Authorization = `Bearer ${ayar.sunucuAnahtari}`;
  }
  return basliklar;
}

async function rpc(
  ayar: SupabaseAyari,
  fetchFn: FetchFn,
  fonksiyon: string,
  parametre: Record<string, unknown>,
): Promise<unknown> {
  let yanit: Response;
  try {
    yanit = await fetchFn(`${ayar.url.replace(/\/+$/, "")}/rest/v1/rpc/${fonksiyon}`, {
      method: "POST",
      headers: supabaseBasliklari(ayar),
      body: JSON.stringify(parametre),
      signal: AbortSignal.timeout(ISTEK_SURESI_MS),
    });
  } catch (e) {
    throw new Error(
      `rpc_hatasi: ${fonksiyon} ag_hatasi ${e instanceof Error ? e.name : ""}`.trim(),
    );
  }
  const govde = await yanit.json().catch(() => null);
  if (!yanit.ok) {
    const kod = (govde as Record<string, unknown> | null)?.code ?? "";
    const mesaj = (govde as Record<string, unknown> | null)?.message ?? "";
    throw new Error(
      `rpc_hatasi: ${fonksiyon} HTTP ${yanit.status} ${kod} ${mesaj}`.trim(),
    );
  }
  return govde;
}

// ---------------------------------------------------------------------------
// Bir tur
// ---------------------------------------------------------------------------
export interface TurOzeti {
  ayrilan: number;
  gonderilen: number;
  hatali: number;
  gecersiz_token: number;
  sonucu_yazilamayan: number;
  durduruldu: boolean;
  sure_doldu: boolean;
}

export interface TurGirdisi {
  supabase: SupabaseAyari;
  hesap: ServisHesabi;
  fetchFn: FetchFn;
  limit?: number;
  fcmKoku?: string;
  /** Tur içinde yeniden kullanılmak üzere hazır bilet (yoksa alınır). */
  bilet?: string;
  /** Bu süreden sonra yeni gönderim başlatılmaz (varsayılan SURE_SINIRI_MS). */
  sureSiniriMs?: number;
  /** Testlerde zamanı vermek için; varsayılan Date.now. */
  saat?: () => number;
}

export async function turuCalistir(girdi: TurGirdisi): Promise<TurOzeti> {
  const { supabase, hesap, fetchFn } = girdi;
  const saat = girdi.saat ?? Date.now;
  const baslangic = saat();
  const sureSiniri = girdi.sureSiniriMs ?? SURE_SINIRI_MS;
  const ozet: TurOzeti = {
    ayrilan: 0,
    gonderilen: 0,
    hatali: 0,
    gecersiz_token: 0,
    sonucu_yazilamayan: 0,
    durduruldu: false,
    sure_doldu: false,
  };

  // 1) Önce bilet: alınamazsa satır ayırmadan çık (hata yukarı fırlar).
  const bilet = girdi.bilet ?? await erisimBiletiAl(hesap, fetchFn);

  // 2) Ayır
  const satirlar = await rpc(supabase, fetchFn, "claim_alert_pushes", {
    p_limit: girdi.limit ?? VARSAYILAN_LIMIT,
  }) as Gonderim[];
  ozet.ayrilan = satirlar.length;

  const adres = `${(girdi.fcmKoku ?? FCM_KOKU).replace(/\/+$/, "")}/v1/projects/${
    encodeURIComponent(hesap.project_id)
  }/messages:send`;

  // 3) Gönder, 4) sonucu yaz
  for (const satir of satirlar) {
    // Süre dolduysa kalan satırlar gönderilmez; 'failed' yazılır ve deneme hakkı
    // varsa bir sonraki turda (1 dakika sonra) yeniden denenir. Tur platform
    // tarafından yarıda kesilseydi satırlar 'sending'de kalır, 5 dakika beklerdi.
    if (!ozet.durduruldu && !ozet.sure_doldu && saat() - baslangic > sureSiniri) {
      ozet.sure_doldu = true;
    }
    let sonuc: Sonuc;
    if (ozet.sure_doldu && !ozet.durduruldu) {
      sonuc = {
        durum: "failed",
        hata: "sure_doldu: tur süresi doldu, gönderilmedi",
        durdur: false,
      };
    } else if (ozet.durduruldu) {
      sonuc = {
        durum: "failed",
        hata: "tur_durduruldu: kimlik/izin hatası",
        durdur: true,
      };
    } else {
      try {
        const yanit = await fetchFn(adres, {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            Authorization: `Bearer ${bilet}`,
          },
          body: JSON.stringify(fcmMesaji(satir)),
          signal: AbortSignal.timeout(ISTEK_SURESI_MS),
        });
        const govde = await yanit.json().catch(() => ({}));
        sonuc = sonucuSiniflandir(yanit.status, govde);
      } catch (e) {
        sonuc = {
          durum: "failed",
          hata: `ag_hatasi: ${e instanceof Error ? e.name : "bilinmeyen"}`,
          durdur: false,
        };
      }
      if (sonuc.durum === "failed" && sonuc.durdur) ozet.durduruldu = true;
    }

    if (sonuc.durum === "sent") ozet.gonderilen++;
    else if (sonuc.durum === "invalid_token") ozet.gecersiz_token++;
    else ozet.hatali++;

    try {
      await rpc(supabase, fetchFn, "finish_alert_push", {
        p_delivery_id: satir.delivery_id,
        p_status: sonuc.durum,
        p_fcm_message_id: sonuc.durum === "sent" ? sonuc.mesajAdi : null,
        p_error: sonuc.durum === "sent" ? null : sonuc.hata,
      });
    } catch (e) {
      // Satır 'sending' kalır; 5 dakika sonra claim yeniden alır.
      ozet.sonucu_yazilamayan++;
      console.error(
        `sonuc_yazilamadi delivery=${satir.delivery_id}: ${e instanceof Error ? e.message : e}`,
      );
    }
  }
  return ozet;
}

// ---------------------------------------------------------------------------
// Tetikleme sırrı
// ---------------------------------------------------------------------------
/** Zamanlayıcının gönderdiği x-push-secret başlığını sabit sürede karşılaştırır. */
export function sirEsitMi(gelen: string | null, beklenen: string): boolean {
  if (gelen === null) return false;
  const a = new TextEncoder().encode(gelen);
  const b = new TextEncoder().encode(beklenen);
  let fark = a.length ^ b.length;
  for (let i = 0; i < b.length; i++) fark |= (a[i] ?? 0) ^ b[i];
  return fark === 0;
}
