import 'package:flutter/material.dart';

import '../admin_ui_theme.dart';
import '../../shared/ai_chat_sheet.dart';

class SuperAdminAiChatPopup extends StatelessWidget {
  const SuperAdminAiChatPopup({
    super.key,
    required this.onClose,
    this.onDragUpdate,
    this.onResizeUpdate,
  });

  final VoidCallback onClose;
  final GestureDragUpdateCallback? onDragUpdate;
  final GestureDragUpdateCallback? onResizeUpdate;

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
      headerColor: SuperAdminUiTheme.primary,
      assistantLogoAsset: 'assets/images/logo_nusaniaga.png',
      enableSuperAdminCommands: true,
      onDragUpdate: onDragUpdate,
      onResizeUpdate: onResizeUpdate,
    );
  }
}
