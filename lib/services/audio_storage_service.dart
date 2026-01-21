import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AudioRecording {
  final String id;
  final String title;
  final String path;
  final int durationSeconds;
  final DateTime recordedAt;
  final String? transcription;

  AudioRecording({
    required this.id,
    required this.title,
    required this.path,
    required this.durationSeconds,
    required this.recordedAt,
    this.transcription,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'path': path,
    'durationSeconds': durationSeconds,
    'recordedAt': recordedAt.toIso8601String(),
    'transcription': transcription,
  };

  factory AudioRecording.fromJson(Map<String, dynamic> json) => AudioRecording(
    id: json['id'] as String,
    title: json['title'] as String,
    path: json['path'] as String,
    durationSeconds: json['durationSeconds'] as int,
    recordedAt: DateTime.parse(json['recordedAt'] as String),
    transcription: json['transcription'] as String?,
  );
}

class AudioStorageService {
  static const String _storageKey = 'audio_recordings';
  static AudioStorageService? _instance;

  AudioStorageService._();

  static AudioStorageService get instance =>
      _instance ??= AudioStorageService._();

  /// Save a recording to persistent storage
  Future<void> saveRecording({
    required String title,
    required String filePath,
    required int durationSeconds,
    String? transcription,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final recordings = await getAllRecordings();

      final newRecording = AudioRecording(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        title: title,
        path: filePath,
        durationSeconds: durationSeconds,
        recordedAt: DateTime.now(),
        transcription: transcription,
      );

      recordings.add(newRecording);
      final jsonList = recordings.map((r) => r.toJson()).toList();
      await prefs.setString(_storageKey, jsonEncode(jsonList));

      debugPrint('✅ Recording saved: $title');
    } catch (e) {
      debugPrint('❌ Error saving recording: $e');
      rethrow;
    }
  }

  /// Get all saved recordings
  Future<List<AudioRecording>> getAllRecordings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = prefs.getString(_storageKey);

      if (jsonString == null) return [];

      final jsonList = jsonDecode(jsonString) as List;
      return jsonList
          .map((item) => AudioRecording.fromJson(item as Map<String, dynamic>))
          .toList()
        ..sort(
          (a, b) => b.recordedAt.compareTo(a.recordedAt),
        ); // Sort by newest first
    } catch (e) {
      debugPrint('❌ Error loading recordings: $e');
      return [];
    }
  }

  /// Get most recent N recordings
  Future<List<AudioRecording>> getRecentRecordings({int limit = 3}) async {
    final all = await getAllRecordings();
    return all.take(limit).toList();
  }

  /// Delete a recording
  Future<void> deleteRecording(String id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final recordings = await getAllRecordings();
      recordings.removeWhere((r) => r.id == id);

      final jsonList = recordings.map((r) => r.toJson()).toList();
      await prefs.setString(_storageKey, jsonEncode(jsonList));

      debugPrint('✅ Recording deleted: $id');
    } catch (e) {
      debugPrint('❌ Error deleting recording: $e');
      rethrow;
    }
  }

  /// Update recording title
  Future<void> updateTitle(String id, String newTitle) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final recordings = await getAllRecordings();

      final index = recordings.indexWhere((r) => r.id == id);
      if (index >= 0) {
        recordings[index] = AudioRecording(
          id: recordings[index].id,
          title: newTitle,
          path: recordings[index].path,
          durationSeconds: recordings[index].durationSeconds,
          recordedAt: recordings[index].recordedAt,
          transcription: recordings[index].transcription,
        );

        final jsonList = recordings.map((r) => r.toJson()).toList();
        await prefs.setString(_storageKey, jsonEncode(jsonList));

        debugPrint('✅ Title updated: $newTitle');
      }
    } catch (e) {
      debugPrint('❌ Error updating title: $e');
      rethrow;
    }
  }

  /// Update recording transcription
  Future<void> updateRecordingTranscription(
    String title,
    String transcription,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final recordings = await getAllRecordings();

      final index = recordings.indexWhere((r) => r.title == title);
      if (index >= 0) {
        recordings[index] = AudioRecording(
          id: recordings[index].id,
          title: recordings[index].title,
          path: recordings[index].path,
          durationSeconds: recordings[index].durationSeconds,
          recordedAt: recordings[index].recordedAt,
          transcription: transcription,
        );

        final jsonList = recordings.map((r) => r.toJson()).toList();
        await prefs.setString(_storageKey, jsonEncode(jsonList));

        debugPrint('✅ Transcription updated for: $title');
      }
    } catch (e) {
      debugPrint('❌ Error updating transcription: $e');
      rethrow;
    }
  }

  /// Format duration for display
  static String formatDuration(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}
