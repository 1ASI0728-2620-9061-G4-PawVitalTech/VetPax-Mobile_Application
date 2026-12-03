import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants.dart';

class SatisfactionSurveyService {
  const SatisfactionSurveyService._();

  static Future<void> open(BuildContext context) async {
    try {
      final uri = Uri.parse(satisfactionSurveyUrl);

      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);

      if (!opened) {
        throw StateError('No se pudo abrir la encuesta.');
      }
    } catch (_) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo abrir la encuesta. Inténtalo nuevamente.'),
        ),
      );
    }
  }
}
