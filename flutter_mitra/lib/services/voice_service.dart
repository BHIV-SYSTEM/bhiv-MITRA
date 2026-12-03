import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';

class VoiceService {
  final stt.SpeechToText _speech = stt.SpeechToText();
  final FlutterTts _tts = FlutterTts();

  bool _isSpeechInitialized = false;
  bool _isListening = false;
  bool _isSpeaking = false;

  bool get isListening => _isListening;
  bool get isSpeaking => _isSpeaking;

  Future<void> init() async {
    if (!_isSpeechInitialized) {
      _isSpeechInitialized = await _speech.initialize(
        onError: (val) => _isListening = false,
        onStatus: (status) {
          if (status == 'done' || status == 'notListening') {
            _isListening = false;
          }
        },
      );
    }

    await _tts.setLanguage('en-IN'); // Supports Indian English accent
    await _tts.setPitch(1.0);
    await _tts.setSpeechRate(0.5);

    _tts.setCompletionHandler(() {
      _isSpeaking = false;
    });
  }

  Future<void> startListening({
    required Function(String text) onResult,
  }) async {
    await init();
    if (_isSpeechInitialized && !_isListening) {
      _isListening = true;
      await _speech.listen(
        onResult: (result) {
          onResult(result.recognizedWords);
        },
      );
    }
  }

  Future<void> stopListening() async {
    if (_isListening) {
      await _speech.stop();
      _isListening = false;
    }
  }

  Future<void> speak(String text) async {
    await init();
    if (text.isNotEmpty) {
      _isSpeaking = true;
      // Remove markdown chars for clean voice output
      final cleanText = text
          .replaceAll(RegExp(r'[*_#`~]'), '')
          .replaceAll(RegExp(r'\[.*?\]\(.*?\)'), '');
      await _tts.speak(cleanText);
    }
  }

  Future<void> stopSpeaking() async {
    await _tts.stop();
    _isSpeaking = false;
  }
}
