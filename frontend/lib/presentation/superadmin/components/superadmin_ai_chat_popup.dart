import 'package:flutter/material.dart';

import '../../shared/ai_chat_sheet.dart';

class SuperAdminAiChatPopup extends StatelessWidget {
  const SuperAdminAiChatPopup({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return AiAssistantChatPanel(
      onClose: onClose,
      subtitle: 'Asisten Super Admin (Gemini)',
      welcomeMessage:
          'Halo Super Admin! Saya terhubung ke database platform. '
          'Tanyakan ringkasan statistik, pengajuan seller pending, atau katalog produk.',
      quickPrompts: const [
        'Tampilkan ringkasan platform',
        'Ada pengajuan seller pending?',
        'Lihat produk terbaru',
      ],
      headerColor: const Color(0xFF003399),
    );
  }
}
