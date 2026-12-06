import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sky_rush/controllers/leaderboard_controller.dart';
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/core/theme/app_text_styles.dart';
import 'package:sky_rush/widgets/custom_button.dart';

/// One-time player display-name setup shown only when Google Play Games profile
/// name is unavailable at launch (never shown unnecessarily when signed in).
class PlayerNameSetupDialog extends StatefulWidget {
  const PlayerNameSetupDialog({
    super.key,
    required this.controller,
  });

  final LeaderboardController controller;

  @override
  State<PlayerNameSetupDialog> createState() => _PlayerNameSetupDialogState();
}

class _PlayerNameSetupDialogState extends State<PlayerNameSetupDialog> {
  final TextEditingController _nameController = TextEditingController();
  String? _validationError;
  bool _saving = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submitName() async {
    final trimmed = _nameController.text.trim();
    if (trimmed.length < 2) {
      setState(() {
        _validationError = 'Enter at least 2 characters for your flyer name.';
      });
      return;
    }
    setState(() {
      _saving = true;
      _validationError = null;
    });
    try {
      await widget.controller.saveFallbackDisplayName(trimmed);
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _validationError = e.toString();
        });
      }
    }
  }

  Future<void> _signInPlayGames() async {
    setState(() => _saving = true);
    final signedIn = await widget.controller.signInWithPlayGames();
    if (!mounted) return;
    setState(() => _saving = false);
    if (signedIn && widget.controller.profile.value.hasValidName) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canTryGpgsSignIn = widget.controller.profile.value.isConfigured;

    return PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.cardCream,
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: AppColors.inkOutline, width: 3.5),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x5512233C),
                  offset: Offset(0, 10),
                  blurRadius: 0,
                ),
              ],
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppColors.skyBlue, AppColors.royalBlue],
                      ),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.inkOutline, width: 2.5),
                    ),
                    child: const Text(
                      'WELCOME FLYER!',
                      style: TextStyle(
                        fontFamily: AppTextStyles.fontFamily,
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Google Play Games profile name could not be loaded automatically. Enter a display name once for local profile display (global rankings always use your Google Play Games identity once signed in).',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.body,
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _nameController,
                    maxLength: 24,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submitName(),
                    style: const TextStyle(
                      fontFamily: AppTextStyles.fontFamily,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textDark,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Enter flyer name',
                      errorText: _validationError,
                      filled: true,
                      fillColor: Colors.white,
                      counterText: '',
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(
                          color: AppColors.inkOutline,
                          width: 2,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(
                          color: AppColors.cardWarmBorder,
                          width: 2,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(
                          color: AppColors.royalBlue,
                          width: 2.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  CustomButton(
                    width: double.infinity,
                    height: 48,
                    fontSize: 16,
                    label: _saving ? 'SAVING...' : 'SAVE NAME',
                    icon: Icons.check_rounded,
                    color: AppColors.mintGreen,
                    shadowColor: AppColors.emeraldDark,
                    onPressed: _saving ? () {} : _submitName,
                  ),
                  if (canTryGpgsSignIn) ...[
                    const SizedBox(height: 10),
                    CustomButton(
                      width: double.infinity,
                      height: 44,
                      fontSize: 13.5,
                      label: 'SIGN IN PLAY GAMES',
                      icon: Icons.sports_esports_rounded,
                      color: AppColors.sunnyYellow,
                      shadowColor: const Color(0xFFCC8200),
                      textColor: AppColors.inkOutline,
                      onPressed: _saving ? () {} : _signInPlayGames,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows the one-time display name dialog safely if not already open.
Future<void> showOneTimePlayerNameDialogIfNeeded(
  BuildContext context,
  LeaderboardController controller,
) async {
  if (!controller.needsOneTimeNamePrompt.value) return;
  if (Get.isDialogOpen == true) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PlayerNameSetupDialog(controller: controller),
  );
}
