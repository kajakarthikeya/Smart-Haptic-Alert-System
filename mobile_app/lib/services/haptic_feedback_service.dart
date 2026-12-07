import 'vibration_manager.dart';

/// Backward-compatible service facade delegating all vibration requests
/// to the centralized [VibrationManager].
class HapticFeedbackService extends VibrationManager {}
