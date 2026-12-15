import 'package:supabase_flutter/supabase_flutter.dart';

class RecommendedMenu {
  const RecommendedMenu({
    required this.id,
    required this.nama,
    required this.kategori,
    required this.harga,
    this.fotoUrl,
    this.waktuProduksiMenit = 5,
  });

  final String id;
  final String nama;
  final String kategori;
  final int harga;
  final String? fotoUrl;
  final int waktuProduksiMenit;

  factory RecommendedMenu.fromJson(Map<String, dynamic> json) {
    return RecommendedMenu(
      id: json['id'] as String? ?? '',
      nama: json['nama'] as String? ?? '-',
      kategori: json['kategori'] as String? ?? '',
      harga: (json['harga'] as num?)?.toInt() ?? 0,
      fotoUrl: json['foto_url'] as String?,
      waktuProduksiMenit:
          (json['waktu_produksi_menit'] as num?)?.toInt() ?? 5,
    );
  }
}

class AssistantMessage {
  const AssistantMessage({
    required this.isUser,
    required this.text,
    this.recommendedMenus = const [],
    this.isError = false,
  });

  final bool isUser;
  final String text;
  final List<RecommendedMenu> recommendedMenus;
  final bool isError;
}

class AssistantReply {
  const AssistantReply({
    required this.reply,
    required this.recommendedMenus,
  });

  final String reply;
  final List<RecommendedMenu> recommendedMenus;
}

/// Calls the `menu-assistant` Supabase Edge Function which grounds Gemini
/// responses strictly on currently available rows in `public.menus`.
class MenuAssistantRepository {
  MenuAssistantRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<AssistantReply> ask({
    required String message,
    List<AssistantMessage> history = const [],
  }) async {
    final payloadHistory = history
        .where((m) => !m.isError)
        .map((m) => {
              'role': m.isUser ? 'user' : 'model',
              'text': m.text,
            })
        .toList();

    final response = await _client.functions.invoke(
      'menu-assistant',
      body: {
        'message': message,
        'history': payloadHistory,
      },
    );

    final data = response.data;
    if (data is! Map) {
      throw Exception('Respons asisten tidak valid.');
    }

    if (data['error'] != null) {
      throw Exception(data['error'].toString());
    }

    final replyText = (data['reply'] as String?)?.trim() ??
        'Maaf, saya belum bisa menjawab saat ini.';
    final rawMenus = (data['recommended_menus'] as List?) ?? const [];
    final menus = rawMenus
        .whereType<Map>()
        .map((m) => RecommendedMenu.fromJson(Map<String, dynamic>.from(m)))
        .where((m) => m.id.isNotEmpty)
        .toList();

    return AssistantReply(
      reply: replyText,
      recommendedMenus: menus,
    );
  }
}
