import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sky_rush/app/routes.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/core/theme/app_text_styles.dart';
import 'package:sky_rush/widgets/animated_bird_widget.dart';
import 'package:sky_rush/widgets/custom_button.dart';
import 'package:sky_rush/widgets/sky_backdrop.dart';

/// First-launch player name setup screen.
/// Displays only the SkyRush character icon, one name input field, and one
/// Save & Fly button, storing the player's name locally on device.
class PlayerSetupScreen extends StatefulWidget {
  const PlayerSetupScreen({super.key});

  @override
  State<PlayerSetupScreen> createState() => _PlayerSetupScreenState();
}

class _PlayerSetupScreenState extends State<PlayerSetupScreen> {
  late final TextEditingController _nameController;
  String? _validationError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = Get.isRegistered<SettingsController>()
        ? Get.find<SettingsController>().localPlayerName.value
        : '';
    _nameController = TextEditingController(
      text: existing == 'Guest Pilot' ? '' : existing,
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _onSaveAndContinue() async {
    if (_saving) return;
    if (!Get.isRegistered<SettingsController>()) {
      Get.offNamed(AppRoutes.home);
      return;
    }

    final trimmed = _nameController.text.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _validationError = 'Please enter your name.';
      });
      return;
    }

    setState(() {
      _saving = true;
      _validationError = null;
    });

    final settings = Get.find<SettingsController>();
    final saved = await settings.saveLocalPlayerName(trimmed);
    if (!mounted) return;

    if (!saved) {
      setState(() {
        _saving = false;
        _validationError = 'Please enter your name.';
      });
      return;
    }

    Get.offNamed(AppRoutes.home);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SkyBackdrop(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 112,
                      height: 112,
                      decoration: BoxDecoration(
                        color: AppColors.cardCream,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.inkOutline,
                          width: 3.2,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x361B2440),
                            offset: Offset(0, 6),
                            blurRadius: 0,
                          ),
                        ],
                      ),
                      child: const Center(
                        child: AnimatedBirdWidget(size: 82, bobAmplitude: 6),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: AppColors.cardCream,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: AppColors.inkOutline,
                          width: 3,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x361B2440),
                            offset: Offset(0, 8),
                            blurRadius: 0,
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            key: const Key('player_name_input'),
                            controller: _nameController,
                            maxLength: 20,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _onSaveAndContinue(),
                            onChanged: (_) {
                              if (_validationError != null) {
                                setState(() => _validationError = null);
                              }
                            },
                            style: AppTextStyles.titleMedium,
                            decoration: InputDecoration(
                              hintText: 'Enter Your Name',
                              counterText: '',
                              filled: true,
                              fillColor: Colors.white,
                              prefixIcon: const Icon(
                                Icons.person_rounded,
                                color: AppColors.skyBlue,
                              ),
                              errorText: _validationError,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 15,
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: const BorderSide(
                                  color: AppColors.cardWarmBorder,
                                  width: 2,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: const BorderSide(
                                  color: AppColors.skyBlue,
                                  width: 2.4,
                                ),
                              ),
                              errorBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: const BorderSide(
                                  color: AppColors.coralRed,
                                  width: 2,
                                ),
                              ),
                              focusedErrorBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: const BorderSide(
                                  color: AppColors.coralRed,
                                  width: 2.2,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          CustomButton(
                            key: const Key('save_player_name_button'),
                            label: _saving ? 'SAVING...' : 'SAVE & FLY',
                            icon: Icons.flight_takeoff_rounded,
                            color: AppColors.mintGreen,
                            shadowColor: AppColors.emeraldDark,
                            onPressed: _onSaveAndContinue,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
