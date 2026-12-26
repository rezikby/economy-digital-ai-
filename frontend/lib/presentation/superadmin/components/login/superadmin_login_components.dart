part of '../../views/superadmin_login_view.dart';

class _InlineMessage extends StatelessWidget {
  const _InlineMessage({
    super.key,
    required this.message,
    required this.isSuccess,
  });

  final String message;
  final bool isSuccess;

  @override
  Widget build(BuildContext context) {
    final color = isSuccess ? const Color(0xFF16835D) : const Color(0xFFB54747);
    return Padding(
      padding: const EdgeInsets.only(left: 12, right: 12, bottom: 4),
      child: Semantics(
        liveRegion: true,
        child: Text(
          message,
          style: TextStyle(color: color, fontSize: 13, height: 1.35),
        ),
      ),
    );
  }
}
