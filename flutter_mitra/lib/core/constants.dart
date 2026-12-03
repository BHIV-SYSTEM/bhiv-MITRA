import 'package:flutter/material.dart';

class MitraConstants {
  // Production Backend URL
  static const String baseApiUrl = 'https://mitra.blackholeinfiverse.com';

  // Auth Endpoints
  static const String guestEndpoint = '/api/auth/guest';
  static const String guestAuthEndpoint = '/api/auth/guest';
  static const String loginEndpoint = '/api/auth/login';
  static const String signupEndpoint = '/api/auth/signup';
  static const String meEndpoint = '/api/auth/me';

  // Companion Endpoints
  static const String chatEndpoint = '/api/companion/chat';
  static const String chatStreamEndpoint = '/api/companion/chat/stream';
  static const String briefingEndpoint = '/api/companion/briefing';
  static const String memoryEndpoint = '/api/companion/memory';
  static const String analyticsEndpoint = '/api/companion/analytics';
  static const String workflowRunEndpoint = '/api/workflow/run';
  static const String communicationActionEndpoint = '/api/communication/actions';
  static const String confirmActionEndpoint = '/api/communication/actions';

  // Pages Endpoints (matching web app)
  static const String tasksEndpoint = '/api/pages/tasks';
  static const String calendarEndpoint = '/api/pages/calendar/events';
  static const String remindersEndpoint = '/api/pages/reminders';
  static const String habitsEndpoint = '/api/pages/habits';
  static const String workflowsEndpoint = '/api/pages/workflows/list';

  // Exact Website Design Tokens (from frontend/src/index.css)
  static const Color bgDark = Color(0xFF0A0A0F);        // --surface-base
  static const Color surfaceDark = Color(0xFF111118);   // --surface-raised
  static const Color cardDark = Color(0xFF18181F);      // --surface-elevated
  static const Color overlayDark = Color(0xFF1F1F28);   // --surface-overlay
  static const Color cardDarkBorder = Color(0x14FFFFFF); // rgba(255,255,255,0.08)
  static const Color borderDark = Color(0x14FFFFFF);

  static const Color primaryIndigo = Color(0xFF7C6FF7); // --brand
  static const Color primaryPurple = Color(0xFF7C6FF7); // --brand
  static const Color primaryPurpleGlow = Color(0xFF9D94FF); // --brand-light
  static const Color accentCyan = Color(0xFF60A5FA);    // --info
  static const Color accentGreen = Color(0xFF34D399);   // --success
  static const Color successGreen = Color(0xFF34D399);
  static const Color errorRed = Color(0xFFF87171);      // --error
  static const Color warningAmber = Color(0xFFFBBF24);  // --warning

  static const Color textLight = Color(0xFFF5F4FF);     // --text-primary
  static const Color textPrimary = Color(0xFFF5F4FF);
  static const Color textSecondary = Color(0xFFB0ADC8); // --text-secondary
  static const Color textMuted = Color(0xFF787594);     // --text-muted
}
