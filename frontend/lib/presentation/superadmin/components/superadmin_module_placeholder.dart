import 'package:flutter/material.dart';

import '../admin_ui_theme.dart';

const _moduleText = SuperAdminUiTheme.textPrimary;
const _moduleSecondary = SuperAdminUiTheme.textSecondary;
const _moduleBorder = SuperAdminUiTheme.border;

class SuperAdminModulePlaceholder extends StatelessWidget {
  const SuperAdminModulePlaceholder({
    super.key,
    required this.title,
    required this.icon,
  });

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: _moduleText,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 20),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: SuperAdminUiTheme.surface,
                    border: Border.all(color: _moduleBorder),
                    borderRadius: BorderRadius.circular(
                      SuperAdminUiTheme.cardRadius,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 24, color: _moduleSecondary),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Text(
                          'Halaman ini dapat dibuka, tetapi API '
                          'pengelolaannya belum tersedia. Data tidak '
                          'ditampilkan sampai endpoint terhubung.',
                          style: TextStyle(
                            color: _moduleSecondary,
                            fontSize: 13,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
