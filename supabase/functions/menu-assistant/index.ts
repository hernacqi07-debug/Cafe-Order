// Supabase Edge Function: menu-assistant
// Grounded AI Menu Assistant (RAG-style) using Google AI Studio (Gemini API).
// Strictly recommends ONLY available menus from public.menus.

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

interface ChatHistoryItem {
  role: 'user' | 'model';
  text: string;
}

interface MenuOptionValue {
  nama: string;
  tambahan_harga: number;
}

interface MenuOption {
  nama: string;
  wajib: boolean;
  menu_option_values?: MenuOptionValue[];
}

interface MenuRow {
  id: string;
  nama: string;
  deskripsi: string | null;
  kategori: string | null;
  harga: number;
  foto_url: string | null;
  waktu_produksi_menit: number;
  menu_options?: MenuOption[];
}

function formatRupiah(amount: number): string {
  return `Rp${amount.toLocaleString('id-ID')}`;
}

function buildMenuContext(cafeName: string, menus: MenuRow[]): string {
  if (menus.length === 0) {
    return `Kafe: ${cafeName}\nSaat ini belum ada menu yang tersedia.`;
  }

  const lines = menus.map((m, idx) => {
    const optionsText = (m.menu_options ?? [])
      .map((opt) => {
        const vals = (opt.menu_option_values ?? [])
          .map((v) =>
            v.tambahan_harga > 0
              ? `${v.nama} (+${formatRupiah(v.tambahan_harga)})`
              : v.nama
          )
          .join(', ');
        return `${opt.nama}: [${vals}]`;
      })
      .join('; ');

    return [
      `${idx + 1}. ID: ${m.id}`,
      `   Nama: ${m.nama}`,
      `   Kategori: ${m.kategori ?? 'Lainnya'}`,
      `   Harga: ${formatRupiah(m.harga)}`,
      `   Estimasi: ${m.waktu_produksi_menit} menit`,
      m.deskripsi ? `   Deskripsi: ${m.deskripsi}` : null,
      optionsText ? `   Opsi/Varian: ${optionsText}` : null,
    ]
      .filter(Boolean)
      .join('\n');
  });

  return `Kafe: ${cafeName}\nDaftar Menu yang TERSEDIA saat ini (${menus.length} item):\n\n${lines.join('\n\n')}`;
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  if (req.method !== 'POST') {
    return new Response(JSON.stringify({ error: 'Method not allowed' }), {
      status: 405,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }

  try {
    const geminiApiKey = Deno.env.get('GEMINI_API_KEY');
    if (!geminiApiKey) {
      return new Response(
        JSON.stringify({
          error:
            'GEMINI_API_KEY belum diatur di Supabase Edge Function Secrets.',
        }),
        {
          status: 500,
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        }
      );
    }

    const body = await req.json();
    const message = String(body?.message ?? '').trim();
    const history: ChatHistoryItem[] = Array.isArray(body?.history)
      ? body.history.slice(-8)
      : [];

    if (!message) {
      return new Response(
        JSON.stringify({ error: 'Pesan tidak boleh kosong.' }),
        {
          status: 400,
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        }
      );
    }

    const supabaseUrl = Deno.env.get('SUPABASE_URL')!;
    const supabaseKey =
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ??
      Deno.env.get('SUPABASE_ANON_KEY')!;
    const supabase = createClient(supabaseUrl, supabaseKey);

    // 1. Retrieve cafe name + ONLY available menus from Supabase
    const [cafeRes, menusRes] = await Promise.all([
      supabase.from('cafes').select('nama').limit(1).maybeSingle(),
      supabase
        .from('menus')
        .select(
          'id, nama, deskripsi, kategori, harga, foto_url, waktu_produksi_menit, menu_options(nama, wajib, menu_option_values(nama, tambahan_harga))'
        )
        .eq('is_available', true)
        .order('kategori', { ascending: true })
        .order('nama', { ascending: true }),
    ]);

    if (menusRes.error) {
      throw new Error(`Gagal membaca menu: ${menusRes.error.message}`);
    }

    const cafeName = cafeRes.data?.nama ?? 'Kafe Kami';
    const availableMenus = (menusRes.data ?? []) as MenuRow[];
    const menuContext = buildMenuContext(cafeName, availableMenus);

    // 2. Grounded System Instruction
    const systemInstruction = `Kamu adalah Asisten Menu AI resmi untuk "${cafeName}".
Tugasmu adalah membantu pelanggan memilih dan merekomendasikan makanan/minuman berdasarkan daftar menu yang TERSEDIA di bawah ini.

ATURAN KETAT (WAJIB DIPATUHI):
1. HANYA boleh merekomendasikan menu yang benar-benar tercantum pada "Daftar Menu yang TERSEDIA saat ini" di bawah.
2. DILARANG KERAS mengarang nama menu, harga, varian, atau promo yang tidak ada di daftar.
3. Jika pelanggan meminta menu yang tidak ada di daftar (atau sedang habis), sampaikan dengan ramah dan jujur bahwa menu tersebut sedang tidak tersedia, lalu tawarkan 1-3 alternatif terdekat yang ADA di daftar.
4. Jika pelanggan bertanya di luar topik menu/kafe, arahkan kembali dengan sopan bahwa kamu khusus membantu rekomendasi menu di ${cafeName}.
5. Jawab dalam Bahasa Indonesia yang ramah, ringkas (maksimal 3-4 kalimat atau poin singkat), dan sebutkan harga persis sesuai daftar.
6. Kembalikan JSON dengan format:
   {
     "reply": "jawaban teks untuk pelanggan",
     "recommended_menu_ids": ["id-menu-yang-direkomendasikan"]
   }
   Isi "recommended_menu_ids" HANYA dengan ID persis dari daftar menu di bawah yang kamu rekomendasikan dalam jawaban (maksimal 4 ID, atau [] jika tidak ada rekomendasi spesifik).

${menuContext}`;

    // 3. Build Gemini conversation contents
    const contents = [
      ...history
        .filter((h) => h && typeof h.text === 'string' && h.text.trim())
        .map((h) => ({
          role: h.role === 'model' ? 'model' : 'user',
          parts: [{ text: h.text.trim() }],
        })),
      {
        role: 'user',
        parts: [{ text: message }],
      },
    ];

    const primaryModel = Deno.env.get('GEMINI_MODEL') ?? 'gemini-3.5-flash-lite';
    const candidateModels = Array.from(
      new Set([
        primaryModel,
        'gemini-3.5-flash-lite',
        'gemini-3.5-flash',
        'gemini-2.5-flash-lite',
      ])
    );

    const requestBody = JSON.stringify({
      systemInstruction: {
        parts: [{ text: systemInstruction }],
      },
      contents,
      generationConfig: {
        temperature: 0.3,
        responseMimeType: 'application/json',
        responseSchema: {
          type: 'OBJECT',
          properties: {
            reply: { type: 'STRING' },
            recommended_menu_ids: {
              type: 'ARRAY',
              items: { type: 'STRING' },
            },
          },
          required: ['reply', 'recommended_menu_ids'],
        },
      },
    });

    let geminiJson: Record<string, unknown> | null = null;
    let lastError = '';

    for (const model of candidateModels) {
      const geminiUrl = `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${encodeURIComponent(
        geminiApiKey
      )}`;

      for (let attempt = 0; attempt < 2; attempt++) {
        const geminiResp = await fetch(geminiUrl, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: requestBody,
        });

        if (geminiResp.ok) {
          geminiJson = await geminiResp.json();
          break;
        }

        const errText = await geminiResp.text();
        lastError = `Gemini API (${model}, ${geminiResp.status}): ${errText}`;

        // Retry once on transient overload (503/429), otherwise move to next model
        if ((geminiResp.status === 503 || geminiResp.status === 429) && attempt === 0) {
          await new Promise((r) => setTimeout(r, 700));
          continue;
        }
        break;
      }

      if (geminiJson) break;
    }

    if (!geminiJson) {
      console.error('All Gemini models failed:', lastError);
      return new Response(
        JSON.stringify({
          reply:
            'Server AI Google sedang sibuk sementara. Coba kirim ulang pertanyaanmu beberapa detik lagi ya!',
          recommended_menus: [],
        }),
        {
          status: 200,
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        }
      );
    }

    const candidates = geminiJson['candidates'] as
      | Array<{ content?: { parts?: Array<{ text?: string }> } }>
      | undefined;
    const rawText = candidates?.[0]?.content?.parts?.[0]?.text ?? '{}';

    let parsed: { reply?: string; recommended_menu_ids?: string[] } = {};
    try {
      parsed = JSON.parse(rawText);
    } catch {
      parsed = { reply: rawText, recommended_menu_ids: [] };
    }

    // 4. Strictly validate recommended menu IDs against available DB rows
    const menuById = new Map(availableMenus.map((m) => [m.id, m]));
    const recommendedMenus = Array.from(
      new Set(parsed.recommended_menu_ids ?? [])
    )
      .map((id) => menuById.get(id))
      .filter((m): m is MenuRow => Boolean(m))
      .slice(0, 4)
      .map((m) => ({
        id: m.id,
        nama: m.nama,
        kategori: m.kategori,
        harga: m.harga,
        foto_url: m.foto_url,
        waktu_produksi_menit: m.waktu_produksi_menit,
      }));

    return new Response(
      JSON.stringify({
        reply:
          parsed.reply?.trim() ||
          'Maaf, saya belum bisa memproses pertanyaan itu. Coba tanyakan rekomendasi kopi atau camilan kami!',
        recommended_menus: recommendedMenus,
      }),
      {
        status: 200,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      }
    );
  } catch (err) {
    const msg = err instanceof Error ? err.message : String(err);
    return new Response(JSON.stringify({ error: msg }), {
      status: 500,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }
});
