// gonderim.ts birim testleri (Issue #73). Ağa çıkmaz: Google ve Supabase yerine
// sahte fetch kullanılır; gerçek anahtar ya da token gerekmez.
// Çalıştırma:  deno test supabase/functions/send-alert-push/

// Sahte fetch'ler gerçeğiyle aynı imzayı (async) taşır; içlerinde await gerekmez.
// deno-lint-ignore-file require-await

import {
  ANDROID_KANALI,
  erisimBiletiAl,
  FCM_KAPSAMI,
  fcmMesaji,
  type FetchFn,
  type Gonderim,
  imzaliJwt,
  type ServisHesabi,
  servisHesabiniOku,
  sirEsitMi,
  sonucuSiniflandir,
  turuCalistir,
} from "./gonderim.ts";

// --- küçük yardımcılar (dış kütüphane yok) -----------------------------------
function esit(gelen: unknown, beklenen: unknown, mesaj: string) {
  const a = JSON.stringify(gelen);
  const b = JSON.stringify(beklenen);
  if (a !== b) throw new Error(`${mesaj}\n  beklenen: ${b}\n  gelen:    ${a}`);
}
function dogru(kosul: unknown, mesaj: string) {
  if (!kosul) throw new Error(mesaj);
}
async function hataVerir(fn: () => unknown, icermeli: string) {
  try {
    await fn();
  } catch (e) {
    const m = e instanceof Error ? e.message : String(e);
    dogru(m.includes(icermeli), `hata "${icermeli}" içermeli; gelen: ${m}`);
    return;
  }
  throw new Error(`hata bekleniyordu (${icermeli})`);
}
function b64urlCoz(s: string): ArrayBuffer {
  const b = atob(
    s.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((s.length + 3) % 4),
  );
  const tampon = new ArrayBuffer(b.length);
  const bayt = new Uint8Array(tampon);
  for (let i = 0; i < b.length; i++) bayt[i] = b.charCodeAt(i);
  return tampon;
}

/** Testte kullanılmak üzere sahte bir servis hesabı ve onu doğrulayacak açık anahtar üretir. */
async function sahteHesap(): Promise<{ hesap: ServisHesabi; acik: CryptoKey }> {
  const cift = await crypto.subtle.generateKey(
    {
      name: "RSASSA-PKCS1-v1_5",
      modulusLength: 2048,
      publicExponent: new Uint8Array([1, 0, 1]),
      hash: "SHA-256",
    },
    true,
    ["sign", "verify"],
  );
  const der = new Uint8Array(
    await crypto.subtle.exportKey("pkcs8", cift.privateKey),
  );
  const b64 = btoa(String.fromCharCode(...der)).replace(/(.{64})/g, "$1\n");
  return {
    hesap: {
      project_id: "test-projesi",
      client_email: "test@test-projesi.iam.gserviceaccount.com",
      private_key: `-----BEGIN PRIVATE KEY-----\n${b64}\n-----END PRIVATE KEY-----\n`,
      token_uri: "https://oauth.test.invalid/token",
    },
    acik: cift.publicKey,
  };
}

const ORNEK: Gonderim = {
  delivery_id: "d0000000-0000-4000-8000-000000000001",
  alert_id: "a0000000-0000-4000-8000-000000000001",
  patient_id: "p0000000-0000-4000-8000-000000000001",
  kind: "major_interaction",
  token: "TEST-token-1",
  attempts: 1,
};

// --- servis hesabı --------------------------------------------------------------
Deno.test("servis hesabı: boş, bozuk, eksik ve yanlış türde JSON reddedilir", async () => {
  await hataVerir(() => servisHesabiniOku(undefined), "servis_hesabi_yok");
  await hataVerir(() => servisHesabiniOku("{bozuk"), "servis_hesabi_bozuk");
  await hataVerir(
    () => servisHesabiniOku(JSON.stringify({ project_id: "p", client_email: "e" })),
    "servis_hesabi_eksik: private_key, token_uri",
  );
  await hataVerir(
    () =>
      servisHesabiniOku(JSON.stringify({
        type: "authorized_user",
        project_id: "p",
        client_email: "e",
        private_key: "k",
        token_uri: "u",
      })),
    "servis_hesabi_turu",
  );
  const h = servisHesabiniOku(JSON.stringify({
    type: "service_account",
    project_id: "p",
    client_email: "e",
    private_key: "k",
    token_uri: "u",
    fazladan: "yok sayılır",
  }));
  esit(h, {
    project_id: "p",
    client_email: "e",
    private_key: "k",
    token_uri: "u",
  }, "alanlar");
});

// --- JWT ve bilet ---------------------------------------------------------------
Deno.test("JWT: RS256 imzası açık anahtarla doğrulanır, alanlar Google'ın beklediği gibi", async () => {
  const { hesap, acik } = await sahteHesap();
  const jwt = await imzaliJwt(hesap, 1_000_000);
  const [b, i, s] = jwt.split(".");
  esit(JSON.parse(new TextDecoder().decode(b64urlCoz(b))), {
    alg: "RS256",
    typ: "JWT",
  }, "başlık");
  esit(
    JSON.parse(new TextDecoder().decode(b64urlCoz(i))),
    {
      iss: hesap.client_email,
      scope: FCM_KAPSAMI,
      aud: hesap.token_uri,
      iat: 1_000_000,
      exp: 1_003_600,
    },
    "içerik",
  );
  const gecerli = await crypto.subtle.verify(
    "RSASSA-PKCS1-v1_5",
    acik,
    b64urlCoz(s),
    new TextEncoder().encode(`${b}.${i}`),
  );
  dogru(gecerli, "imza doğrulanmalı");
});

Deno.test("bilet: doğru biçimde istenir; hata yanıtında anahtar sızdırmadan durur", async () => {
  const { hesap } = await sahteHesap();
  let istenen: URLSearchParams | null = null;
  const iyi: FetchFn = async (url, init) => {
    esit(
      String(url),
      hesap.token_uri,
      "bilet adresi servis hesabındaki token_uri olmalı",
    );
    istenen = new URLSearchParams(String(init?.body));
    return Response.json({ access_token: "ya29.TEST", expires_in: 3599 });
  };
  esit(await erisimBiletiAl(hesap, iyi), "ya29.TEST", "bilet");
  esit(
    istenen!.get("grant_type"),
    "urn:ietf:params:oauth:grant-type:jwt-bearer",
    "grant_type",
  );
  dogru(
    istenen!.get("assertion")!.split(".").length === 3,
    "assertion bir JWT olmalı",
  );

  const kopuk: FetchFn = async () => {
    throw new TypeError("bağlantı koptu");
  };
  await hataVerir(() => erisimBiletiAl(hesap, kopuk), "bilet_alinamadi: ag_hatasi TypeError");
  await hataVerir(
    () => erisimBiletiAl({ ...hesap, private_key: "bozuk" }, iyi),
    "bilet_alinamadi: private_key okunamadı",
  );

  const kotu: FetchFn = async () => Response.json({ error: "invalid_grant" }, { status: 400 });
  try {
    await erisimBiletiAl(hesap, kotu);
    throw new Error("hata bekleniyordu");
  } catch (e) {
    const m = (e as Error).message;
    dogru(m.includes("bilet_alinamadi: HTTP 400 invalid_grant"), m);
    dogru(!m.includes("PRIVATE KEY"), "hata mesajında anahtar olmamalı");
  }
});

// --- bildirim içeriği -----------------------------------------------------------
Deno.test("mesaj: kilit ekranında ilaç/hasta bilgisi yok; kanal, etiket ve görünürlük doğru", () => {
  const m = fcmMesaji(ORNEK).message;
  esit(m.token, "TEST-token-1", "token");
  esit(m.notification.title, "Yakın uyarısı (DEMO)", "başlık");
  dogru(
    m.notification.body.startsWith("DEMO · "),
    "metin DEMO etiketli olmalı",
  );
  dogru(m.notification.body.includes("etkileşim"), "etkileşim metni");
  esit(m.data, {
    tur: "yakin_uyarisi",
    alert_id: ORNEK.alert_id,
    patient_id: ORNEK.patient_id,
    kind: ORNEK.kind,
  }, "data");
  dogru(
    Object.values(m.data).every((v) => typeof v === "string"),
    "FCM data değerleri metin olmalı",
  );
  esit(m.android, {
    priority: "HIGH",
    notification: {
      channel_id: ANDROID_KANALI,
      tag: ORNEK.alert_id,
      visibility: "PRIVATE",
    },
  }, "android");

  const doz = fcmMesaji({ ...ORNEK, kind: "unconfirmed_dose" }).message.notification.body;
  dogru(
    doz.includes("doz onayı kaydedilmedi"),
    "doz metni 'alınmadı' değil 'onay kaydedilmedi' demeli",
  );
  dogru(!doz.includes("alınmadı"), "doz metni 'alınmadı' dememeli");
  const bilinmeyen = fcmMesaji({ ...ORNEK, kind: "yeni_tur" }).message.notification.body;
  dogru(
    bilinmeyen.includes("yakın uyarınız"),
    "bilinmeyen tür genel metne düşmeli",
  );
});

// --- FCM yanıtı -----------------------------------------------------------------
function fcmHata(kod: number, durum: string, fcmKodu?: string) {
  return {
    error: {
      code: kod,
      message: "test mesajı",
      status: durum,
      details: fcmKodu
        ? [{
          "@type": "type.googleapis.com/google.firebase.fcm.v1.FcmError",
          errorCode: fcmKodu,
        }]
        : [],
    },
  };
}

Deno.test("sınıflandırma: FCM yanıtları doğru sonuca düşer", () => {
  esit(sonucuSiniflandir(200, { name: "projects/p/messages/1" }), {
    durum: "sent",
    mesajAdi: "projects/p/messages/1",
  }, "200");
  esit(sonucuSiniflandir(200, {}).durum, "failed", "200 ama ad yok");
  esit(sonucuSiniflandir(404, fcmHata(404, "NOT_FOUND", "UNREGISTERED")), {
    durum: "invalid_token",
    hata: "UNREGISTERED: test mesajı",
  }, "UNREGISTERED");
  esit(
    sonucuSiniflandir(
      403,
      fcmHata(403, "PERMISSION_DENIED", "SENDER_ID_MISMATCH"),
    ).durum,
    "invalid_token",
    "SENDER_ID_MISMATCH",
  );
  esit(
    sonucuSiniflandir(
      400,
      fcmHata(400, "INVALID_ARGUMENT", "INVALID_ARGUMENT"),
    ),
    {
      durum: "failed",
      hata: "INVALID_ARGUMENT: test mesajı",
      durdur: false,
    },
    "INVALID_ARGUMENT token'ı silmemeli",
  );
  esit(sonucuSiniflandir(401, fcmHata(401, "UNAUTHENTICATED")), {
    durum: "failed",
    hata: "UNAUTHENTICATED: test mesajı",
    durdur: true,
  }, "401 turu durdurmalı");
  esit(
    (sonucuSiniflandir(403, fcmHata(403, "PERMISSION_DENIED")) as {
      durdur: boolean;
    }).durdur,
    true,
    "izin hatası turu durdurmalı",
  );
  esit(
    sonucuSiniflandir(
      429,
      fcmHata(429, "RESOURCE_EXHAUSTED", "QUOTA_EXCEEDED"),
    ),
    { durum: "failed", hata: "QUOTA_EXCEEDED: test mesajı", durdur: false },
    "429",
  );
  esit(sonucuSiniflandir(503, null), {
    durum: "failed",
    hata: "HTTP_503",
    durdur: false,
  }, "503");
});

// --- tur ------------------------------------------------------------------------
interface Kayit {
  url: string;
  basliklar: Record<string, string>;
  govde: unknown;
}

function sahteSunucu(
  satirlar: Gonderim[],
  fcmYanitlari: Array<[number, unknown] | Error>,
  secenek: { biletHatasi?: boolean; finishHatasi?: boolean } = {},
) {
  const kayitlar: Kayit[] = [];
  let fcmSirasi = 0;
  const fetchFn: FetchFn = async (url, init) => {
    const u = String(url);
    const basliklar = Object.fromEntries(new Headers(init?.headers).entries());
    let govde: unknown = init?.body;
    try {
      govde = JSON.parse(String(init?.body));
    } catch { /* form gövdesi */ }
    kayitlar.push({ url: u, basliklar, govde });

    if (u === "https://oauth.test.invalid/token") {
      return secenek.biletHatasi
        ? Response.json({ error: "invalid_grant" }, { status: 400 })
        : Response.json({ access_token: "ya29.TEST" });
    }
    if (u.endsWith("/rest/v1/rpc/claim_alert_pushes")) {
      return Response.json(satirlar);
    }
    if (u.endsWith("/rest/v1/rpc/finish_alert_push")) {
      return secenek.finishHatasi
        ? Response.json({ code: "XX000", message: "test" }, { status: 500 })
        : Response.json(true);
    }
    if (u.startsWith("https://fcm.test.invalid/")) {
      const y = fcmYanitlari[fcmSirasi++];
      if (y instanceof Error) throw y;
      return Response.json(y[1], { status: y[0] });
    }
    throw new Error(`beklenmeyen adres: ${u}`);
  };
  return { fetchFn, kayitlar };
}

function satir(n: number): Gonderim {
  return {
    ...ORNEK,
    delivery_id: `d${n}`,
    alert_id: `a${n}`,
    token: `TEST-token-${n}`,
  };
}

Deno.test("tur: gönderilen, ölü token ve geçici hata ayrı ayrı yazılır", async () => {
  const { hesap } = await sahteHesap();
  const { fetchFn, kayitlar } = sahteSunucu(
    [satir(1), satir(2), satir(3)],
    [
      [200, { name: "projects/test-projesi/messages/1" }],
      [404, fcmHata(404, "NOT_FOUND", "UNREGISTERED")],
      [503, fcmHata(503, "UNAVAILABLE", "UNAVAILABLE")],
    ],
  );
  const ozet = await turuCalistir({
    supabase: {
      url: "https://proje.test.invalid/",
      sunucuAnahtari: "sb_secret_TEST",
    },
    hesap,
    fetchFn,
    fcmKoku: "https://fcm.test.invalid",
  });
  esit(ozet, {
    ayrilan: 3,
    gonderilen: 1,
    hatali: 1,
    gecersiz_token: 1,
    sonucu_yazilamayan: 0,
    durduruldu: false,
    sure_doldu: false,
  }, "özet");

  // Sıra: bilet → ayır → (gönder → yaz) × 3
  esit(kayitlar.map((k) => k.url.replace(/^https:\/\/[^/]+/, "")), [
    "/token",
    "/rest/v1/rpc/claim_alert_pushes",
    "/v1/projects/test-projesi/messages:send",
    "/rest/v1/rpc/finish_alert_push",
    "/v1/projects/test-projesi/messages:send",
    "/rest/v1/rpc/finish_alert_push",
    "/v1/projects/test-projesi/messages:send",
    "/rest/v1/rpc/finish_alert_push",
  ], "çağrı sırası");

  const ayir = kayitlar[1];
  esit(ayir.govde, { p_limit: 50 }, "varsayılan limit");
  esit(
    ayir.basliklar.apikey,
    "sb_secret_TEST",
    "yeni anahtar apikey başlığında",
  );
  dogru(
    !("authorization" in ayir.basliklar),
    "yeni anahtar Authorization başlığına konmamalı",
  );

  esit(
    kayitlar[2].basliklar.authorization,
    "Bearer ya29.TEST",
    "FCM'e bilet gitmeli",
  );
  esit(
    kayitlar.filter((k) => k.url.endsWith("finish_alert_push")).map((k) => k.govde),
    [
      {
        p_delivery_id: "d1",
        p_status: "sent",
        p_fcm_message_id: "projects/test-projesi/messages/1",
        p_error: null,
      },
      {
        p_delivery_id: "d2",
        p_status: "invalid_token",
        p_fcm_message_id: null,
        p_error: "UNREGISTERED: test mesajı",
      },
      {
        p_delivery_id: "d3",
        p_status: "failed",
        p_fcm_message_id: null,
        p_error: "UNAVAILABLE: test mesajı",
      },
    ],
    "sonuç yazımları",
  );
});

Deno.test("tur: eski service_role anahtarı Authorization başlığına da konur", async () => {
  const { hesap } = await sahteHesap();
  const { fetchFn, kayitlar } = sahteSunucu([], []);
  await turuCalistir({
    supabase: {
      url: "https://proje.test.invalid",
      sunucuAnahtari: "eyJ.TEST.jwt",
    },
    hesap,
    fetchFn,
  });
  esit(
    kayitlar[1].basliklar.authorization,
    "Bearer eyJ.TEST.jwt",
    "eski anahtar",
  );
});

Deno.test("tur: bilet alınamazsa hiçbir satır ayrılmaz", async () => {
  const { hesap } = await sahteHesap();
  const { fetchFn, kayitlar } = sahteSunucu([satir(1)], [], {
    biletHatasi: true,
  });
  await hataVerir(
    () =>
      turuCalistir({
        supabase: {
          url: "https://proje.test.invalid",
          sunucuAnahtari: "sb_secret_TEST",
        },
        hesap,
        fetchFn,
      }),
    "bilet_alinamadi",
  );
  dogru(
    !kayitlar.some((k) => k.url.includes("claim_alert_pushes")),
    "claim çağrılmamalı",
  );
});

Deno.test("tur: kimlik hatasında kalan mesajlar FCM'e gönderilmez, hepsi failed yazılır", async () => {
  const { hesap } = await sahteHesap();
  const { fetchFn, kayitlar } = sahteSunucu(
    [satir(1), satir(2), satir(3)],
    [[401, fcmHata(401, "UNAUTHENTICATED")]],
  );
  const ozet = await turuCalistir({
    supabase: {
      url: "https://proje.test.invalid",
      sunucuAnahtari: "sb_secret_TEST",
    },
    hesap,
    fetchFn,
    fcmKoku: "https://fcm.test.invalid",
  });
  esit(ozet.durduruldu, true, "durduruldu");
  esit(ozet.hatali, 3, "üçü de hatalı");
  esit(
    kayitlar.filter((k) => k.url.includes("messages:send")).length,
    1,
    "FCM'e tek istek",
  );
  esit(
    kayitlar.filter((k) => k.url.endsWith("finish_alert_push")).map((k) =>
      (k.govde as Record<string, string>).p_status
    ),
    ["failed", "failed", "failed"],
    "hepsi failed",
  );
});

Deno.test("tur: ağ hatası failed olur; sonuç yazılamazsa sayılır, tur sürer", async () => {
  const { hesap } = await sahteHesap();
  const ag = sahteSunucu([satir(1)], [new TypeError("bağlantı koptu")]);
  const ozet1 = await turuCalistir({
    supabase: {
      url: "https://proje.test.invalid",
      sunucuAnahtari: "sb_secret_TEST",
    },
    hesap,
    fetchFn: ag.fetchFn,
    fcmKoku: "https://fcm.test.invalid",
  });
  esit(ozet1.hatali, 1, "ağ hatası hatalı sayılmalı");
  esit(
    (ag.kayitlar.at(-1)!.govde as Record<string, string>).p_error,
    "ag_hatasi: TypeError",
    "ağ hatası metni (ayrıntı/token yok)",
  );

  const yazilamayan = sahteSunucu(
    [satir(1), satir(2)],
    [[200, { name: "m1" }], [200, { name: "m2" }]],
    { finishHatasi: true },
  );
  const ozet2 = await turuCalistir({
    supabase: {
      url: "https://proje.test.invalid",
      sunucuAnahtari: "sb_secret_TEST",
    },
    hesap,
    fetchFn: yazilamayan.fetchFn,
    fcmKoku: "https://fcm.test.invalid",
  });
  esit(
    [ozet2.gonderilen, ozet2.sonucu_yazilamayan],
    [2, 2],
    "iki gönderim, iki yazılamayan",
  );
});

Deno.test("tur: süre sınırı dolunca kalan satırlar gönderilmez, failed yazılır", async () => {
  const { hesap } = await sahteHesap();
  const { fetchFn, kayitlar } = sahteSunucu(
    [satir(1), satir(2), satir(3)],
    [[200, { name: "m1" }]],
  );
  // Başlangıç 0; 1. satırdan önce 50 sn, 2. satırdan önce 101 sn geçmiş gibi
  const zamanlar = [0, 50_000, 101_000, 102_000];
  const ozet = await turuCalistir({
    supabase: { url: "https://proje.test.invalid", sunucuAnahtari: "sb_secret_TEST" },
    hesap,
    fetchFn,
    fcmKoku: "https://fcm.test.invalid",
    sureSiniriMs: 100_000,
    saat: () => zamanlar.shift() ?? 999_000,
  });
  esit([ozet.sure_doldu, ozet.gonderilen, ozet.hatali], [true, 1, 2], "1 gönderildi, 2 kaldı");
  esit(kayitlar.filter((k) => k.url.includes("messages:send")).length, 1, "FCM'e tek istek");
  esit(
    kayitlar.filter((k) => k.url.endsWith("finish_alert_push")).map((k) => {
      const g = k.govde as Record<string, string>;
      return [g.p_delivery_id, g.p_status, g.p_error];
    }),
    [
      ["d1", "sent", null],
      ["d2", "failed", "sure_doldu: tur süresi doldu, gönderilmedi"],
      ["d3", "failed", "sure_doldu: tur süresi doldu, gönderilmedi"],
    ],
    "kalanlar failed yazılmalı",
  );
});

// --- tetikleme sırrı ------------------------------------------------------------
Deno.test("sır: yalnızca birebir aynı değer kabul edilir", () => {
  const s = "x".repeat(40);
  dogru(sirEsitMi(s, s), "aynı değer");
  dogru(!sirEsitMi(null, s), "başlık yok");
  dogru(!sirEsitMi("", s), "boş");
  dogru(!sirEsitMi(s.slice(0, 39), s), "kısa");
  dogru(!sirEsitMi(s + "x", s), "uzun");
  dogru(!sirEsitMi("y" + s.slice(1), s), "farklı");
});
