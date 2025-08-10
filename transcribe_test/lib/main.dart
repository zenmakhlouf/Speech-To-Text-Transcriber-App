import 'package:flutter/material.dart';
import 'package:flutter_sound/flutter_sound.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart'; // Add this for MediaType
import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:audioplayers/audioplayers.dart';

void main() {
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Voice Transcriber',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
      ),
      home: VoiceTranscriberPage(),
    );
  }
}

class VoiceTranscriberPage extends StatefulWidget {
  @override
  _VoiceTranscriberPageState createState() => _VoiceTranscriberPageState();
}

class _VoiceTranscriberPageState extends State<VoiceTranscriberPage> {
  FlutterSoundRecorder? _audioRecorder;
  final AudioPlayer _audioPlayer = AudioPlayer();
  final TextEditingController _apiUrlController = TextEditingController();

  bool _isRecording = false;
  bool _isTranscribing = false;
  bool _hasRecording = false;
  String? _audioPath;
  String _transcribedText = '';
  String _apiUrl =
      'http://192.168.1.100:8000'; // Replace with your actual IP address
  // For iOS Simulator use: 'http://localhost:8000'
  // For Android Emulator use: 'http://10.0.2.2:8000'
  // For Physical Device use: 'http://YOUR_COMPUTER_IP:8000'

  @override
  void initState() {
    super.initState();
    _initRecorder();
    _apiUrlController.text = _apiUrl;
  }

  Future<void> _initRecorder() async {
    _audioRecorder = FlutterSoundRecorder();
    await _audioRecorder!.openRecorder();
    // Don't request permission here - let flutter_sound do it when recording starts
  }

  Future<void> _startRecording() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final filePath =
          '${directory.path}/recording_${DateTime.now().millisecondsSinceEpoch}.wav';

      print('Attempting to start recording to: $filePath');

      // Let flutter_sound request permission natively when starting to record
      await _audioRecorder!.startRecorder(
        toFile: filePath,
        codec: Codec.pcm16WAV,
        bitRate: 128000,
        sampleRate: 44100,
      );

      setState(() {
        _isRecording = true;
        _hasRecording = false;
        _transcribedText = '';
        _audioPath = filePath;
      });

      print('Recording started successfully');
    } catch (e) {
      print('Error starting recording: $e');

      // Check if it's a permission-related error
      if (e.toString().contains('permission') ||
          e.toString().contains('denied') ||
          e.toString().contains('authorized')) {
        _showErrorSnackBar(
            'Microphone permission denied. Please allow microphone access when prompted.');
      } else {
        _showErrorSnackBar('Failed to start recording: $e');
      }
    }
  }

  Future<void> _stopRecording() async {
    try {
      await _audioRecorder!.stopRecorder();
      setState(() {
        _isRecording = false;
        _hasRecording = true;
      });
    } catch (e) {
      print('Error stopping recording: $e');
      _showErrorSnackBar('Failed to stop recording: $e');
    }
  }

  Future<void> _playRecording() async {
    if (_audioPath != null) {
      try {
        await _audioPlayer.play(DeviceFileSource(_audioPath!));
      } catch (e) {
        print('Error playing recording: $e');
        _showErrorSnackBar('Failed to play recording: $e');
      }
    }
  }

  Future<void> _transcribeAudio() async {
    if (_audioPath == null) return;

    setState(() {
      _isTranscribing = true;
      _transcribedText = '';
    });

    try {
      final file = File(_audioPath!);
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$_apiUrl/transcribe'),
      );

      // Explicitly specify the content type as audio/wav
      request.files.add(
        await http.MultipartFile.fromPath(
          'file',
          file.path,
          filename: 'recording.wav',
          contentType: MediaType('audio', 'wav'), // Add this line
        ),
      );

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = json.decode(response.body);
        setState(() {
          _transcribedText = data['full_text'] ?? 'No transcription available';
        });
      } else {
        final errorData = json.decode(response.body);
        throw Exception(
            'Server error: ${errorData['detail'] ?? 'Unknown error'}');
      }
    } catch (e) {
      print('Error transcribing audio: $e');
      _showErrorSnackBar('Failed to transcribe audio: $e');
    } finally {
      setState(() {
        _isTranscribing = false;
      });
    }
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: Duration(seconds: 3),
      ),
    );
  }

  void _clearRecording() {
    setState(() {
      _hasRecording = false;
      _transcribedText = '';
      _audioPath = null;
    });
  }

  @override
  void dispose() {
    _audioRecorder?.closeRecorder();
    _audioPlayer.dispose();
    _apiUrlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Voice Transcriber'),
        backgroundColor: Colors.blue.shade700,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // API URL Input
            Container(
              margin: EdgeInsets.only(bottom: 20),
              child: TextField(
                controller: _apiUrlController,
                decoration: InputDecoration(
                  labelText: 'API URL',
                  hintText: 'http://YOUR_COMPUTER_IP:8000',
                  border: OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: Icon(Icons.save),
                    onPressed: () {
                      setState(() {
                        _apiUrl = _apiUrlController.text;
                      });
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('API URL updated')),
                      );
                    },
                  ),
                ),
                onSubmitted: (value) {
                  setState(() {
                    _apiUrl = value;
                  });
                },
              ),
            ),

            // Recording Status
            Container(
              padding: EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _isRecording ? Colors.red.shade50 : Colors.grey.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color:
                      _isRecording ? Colors.red.shade200 : Colors.grey.shade200,
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    _isRecording ? Icons.mic : Icons.mic_none,
                    size: 60,
                    color: _isRecording ? Colors.red : Colors.grey,
                  ),
                  SizedBox(height: 10),
                  Text(
                    _isRecording ? 'Recording...' : 'Ready to Record',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w500,
                      color: _isRecording ? Colors.red : Colors.grey.shade700,
                    ),
                  ),
                ],
              ),
            ),

            SizedBox(height: 30),

            // Control Buttons
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                // Record/Stop Button
                ElevatedButton.icon(
                  onPressed: _isRecording ? _stopRecording : _startRecording,
                  icon: Icon(
                      _isRecording ? Icons.stop : Icons.fiber_manual_record),
                  label: Text(_isRecording ? 'Stop' : 'Record'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _isRecording ? Colors.red : Colors.blue,
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  ),
                ),

                // Play Button
                ElevatedButton.icon(
                  onPressed: _hasRecording ? _playRecording : null,
                  icon: Icon(Icons.play_arrow),
                  label: Text('Play'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  ),
                ),

                // Clear Button
                ElevatedButton.icon(
                  onPressed: _hasRecording ? _clearRecording : null,
                  icon: Icon(Icons.clear),
                  label: Text('Clear'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange,
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  ),
                ),
              ],
            ),

            SizedBox(height: 20),

            // Debug Permission Button - Simplified
            Container(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () async {
                  // Just try to start recording - let flutter_sound handle permissions
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content:
                          Text('Tap "Record" to test microphone permission'),
                      backgroundColor: Colors.blue,
                    ),
                  );
                },
                icon: Icon(Icons.info_outline),
                label: Text('Tap Record to Test Permission'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.grey.shade600,
                  foregroundColor: Colors.white,
                ),
              ),
            ),

            SizedBox(height: 20),

            // Transcribe Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed:
                    _hasRecording && !_isTranscribing ? _transcribeAudio : null,
                icon: _isTranscribing
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      )
                    : Icon(Icons.text_fields),
                label: Text(
                    _isTranscribing ? 'Transcribing...' : 'Transcribe Audio'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.purple,
                  foregroundColor: Colors.white,
                  padding: EdgeInsets.symmetric(vertical: 15),
                ),
              ),
            ),

            SizedBox(height: 30),

            // Transcription Result
            if (_transcribedText.isNotEmpty)
              Container(
                width: double.infinity,
                padding: EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.blue.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.text_snippet, color: Colors.blue.shade700),
                        SizedBox(width: 10),
                        Text(
                          'Transcription:',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.blue.shade700,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 10),
                    SelectableText(
                      _transcribedText,
                      style: TextStyle(fontSize: 16),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
