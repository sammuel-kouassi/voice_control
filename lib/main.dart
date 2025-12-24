import 'dart:async';
import 'dart:convert'; // AJOUTÉ : Pour comprendre le JSON envoyé par l'ESP32
import 'package:avatar_glow/avatar_glow.dart';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:http/http.dart' as http;

void main() {
  runApp(const SmartHomeApp());
}

class SmartHomeApp extends StatelessWidget {
  const SmartHomeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Kouassi IoT Controller',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF121212),
        primaryColor: const Color(0xFFBB86FC),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFBB86FC),
          secondary: Color(0xFF03DAC6),
          surface: Color(0xFF1E1E1E),
        ),
        useMaterial3: true,
      ),
      home: const DashboardScreen(),
    );
  }
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late stt.SpeechToText _speech;
  bool _isListening = false;
  String _lastWords = "En attente d'une commande...";
  String _connectionStatus = "Prêt";
  Color _statusColor = Colors.grey;

  // États des LEDs
  bool _isRedOn = false;
  bool _isBlueOn = false;

  // NOUVEAU : États Météo (Pluie)
  int _rainPercent = 0;
  String _weatherStatus = "--";
  Timer? _timer;

  // ⚠️ Vérifie que l'IP est bien celle de ton ESP32
  final String espIp = "192.168.1.9";

  @override
  void initState() {
    super.initState();
    _speech = stt.SpeechToText();

    // NOUVEAU : On lance le timer pour vérifier la pluie toutes les 3 secondes
    _timer = Timer.periodic(const Duration(seconds: 3), (timer) {
      _fetchRainData();
    });
  }

  @override
  void dispose() {
    _timer?.cancel(); // Important : arrêter le timer quand on quitte l'écran
    super.dispose();
  }

  // --- LOGIQUE CAPTEUR PLUIE ---
  Future<void> _fetchRainData() async {
    try {
      final response = await http.get(Uri.parse('http://$espIp/sensor/rain'));
      if (response.statusCode == 200) {
        // On décode le JSON { "percent": 45, "status": "Pluie" }
        final data = jsonDecode(response.body);
        if(mounted) {
          setState(() {
            _rainPercent = data['percent'];
            _weatherStatus = data['status'];
            // Si on reçoit des données, c'est qu'on est connecté
            _connectionStatus = "En ligne";
            _statusColor = Colors.greenAccent;
          });
        }
      }
    } catch (e) {
      // On ne fait rien si ça échoue pour ne pas bloquer l'app
    }
  }

  // --- LOGIQUE VOCALE ---
  void _toggleListening() async {
    if (!_isListening) {
      bool available = await _speech.initialize(
        onError: (val) => setState(() {
          _lastWords = "Erreur micro (Check permissions)";
          _isListening = false;
        }),
      );
      if (available) {
        setState(() => _isListening = true);
        _speech.listen(
          onResult: (val) {
            setState(() {
              _lastWords = val.recognizedWords;
              if (val.finalResult || val.confidence > 0.8) {
                _analyzeCommand(val.recognizedWords);
              }
            });
          },
          localeId: "fr_FR",
        );
      }
    } else {
      setState(() => _isListening = false);
      _speech.stop();
    }
  }

  void _analyzeCommand(String command) {
    command = command.toLowerCase();
    String action = "";
    bool turningOn = false;

    if (command.contains("allume") || command.contains("activer")) {
      action = "on";
      turningOn = true;
    } else if (command.contains("étein") || command.contains("couper")) {
      action = "off";
      turningOn = false;
    } else {
      return;
    }

    if (command.contains("rouge")) {
      _sendCommand("red/$action");
      setState(() => _isRedOn = turningOn);
    } else if (command.contains("bleu")) {
      _sendCommand("blue/$action");
      setState(() => _isBlueOn = turningOn);
    } else if (command.contains("tou") || command.contains("lumière")) {
      _sendCommand("all/$action");
      setState(() {
        _isRedOn = turningOn;
        _isBlueOn = turningOn;
      });
    }
  }

  Future<void> _sendCommand(String route) async {
    setState(() {
      _connectionStatus = "Envoi...";
      _statusColor = Colors.orange;
    });

    final url = Uri.parse('http://$espIp/$route');
    try {
      final response = await http.get(url).timeout(const Duration(seconds: 2));
      if (response.statusCode == 200) {
        setState(() {
          _connectionStatus = "Succès";
          _statusColor = Colors.greenAccent;
        });
      }
    } catch (e) {
      setState(() {
        _connectionStatus = "Erreur";
        _statusColor = Colors.redAccent;
      });
      debugPrint("Erreur: $e");
    }

    Future.delayed(const Duration(seconds: 2), () {
      if(mounted) setState(() => _connectionStatus = "Prêt");
    });
  }

  // --- INTERFACE GRAPHIQUE ---
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. En-tête avec Status
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text("BONJOUR KOUASSI",
                          style: TextStyle(fontSize: 14, color: Colors.grey, letterSpacing: 1.2)),
                      const Text("Smart Home",
                          style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.white)),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _statusColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _statusColor.withOpacity(0.5)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.wifi, size: 16, color: _statusColor),
                        const SizedBox(width: 8),
                        Text(_connectionStatus, style: TextStyle(color: _statusColor, fontSize: 12)),
                      ],
                    ),
                  )
                ],
              ),

              const SizedBox(height: 30),

              // 2. NOUVEAU : Carte Météo (Raindrops)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.blue.shade900, const Color(0xFF3F51B5)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(color: Colors.blue.withOpacity(0.3), blurRadius: 15, offset: const Offset(0, 5))
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text("Météo en direct", style: TextStyle(color: Colors.white70, fontSize: 14)),
                        const SizedBox(height: 5),
                        Text("$_rainPercent%", style: const TextStyle(fontSize: 42, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text(_weatherStatus, style: const TextStyle(fontSize: 16, color: Colors.white, fontWeight: FontWeight.w500)),
                      ],
                    ),
                    Icon(
                      _rainPercent > 30 ? Icons.water_drop : Icons.wb_sunny,
                      color: Colors.white,
                      size: 60,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 30),

              // 3. Cartes des Appareils (LEDs)
              const Text("Appareils Connectés", style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: 16),
              Row(
                children: [
                  _buildDeviceCard("LED Rouge", Icons.lightbulb, Colors.red, _isRedOn),
                  const SizedBox(width: 16),
                  _buildDeviceCard("LED Bleue", Icons.lightbulb, Colors.blue, _isBlueOn),
                ],
              ),

              const Spacer(),

              // 4. Zone de Transcript
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFF2C2C2C),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    const Text("Commande Vocale", style: TextStyle(color: Colors.grey, fontSize: 12)),
                    const SizedBox(height: 10),
                    Text(
                      '"$_lastWords"',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 18, fontStyle: FontStyle.italic, color: Colors.white70),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 30),

              // 5. Bouton Micro
              Center(
                child: AvatarGlow(
                  animate: _isListening,
                  glowColor: Theme.of(context).primaryColor,
                  duration: const Duration(milliseconds: 2000),
                  repeat: true,
                  child: GestureDetector(
                    onTap: _toggleListening,
                    child: Container(
                      height: 80,
                      width: 80,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: _isListening
                              ? [Colors.redAccent, Colors.deepOrange]
                              : [const Color(0xFFBB86FC), const Color(0xFF3700B3)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: (_isListening ? Colors.red : const Color(0xFF3700B3)).withOpacity(0.4),
                            blurRadius: 20,
                            spreadRadius: 5,
                          )
                        ],
                      ),
                      child: Icon(
                        _isListening ? Icons.mic : Icons.mic_none,
                        color: Colors.white,
                        size: 36,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  // Widget personnalisé pour les cartes LED
  Widget _buildDeviceCard(String name, IconData icon, Color color, bool isOn) {
    return Expanded(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isOn ? color.withOpacity(0.2) : const Color(0xFF1E1E1E),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isOn ? color : Colors.transparent,
            width: 2,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isOn ? color : const Color(0xFF2C2C2C),
                shape: BoxShape.circle,
                boxShadow: isOn ? [BoxShadow(color: color.withOpacity(0.6), blurRadius: 10)] : [],
              ),
              child: Icon(icon, color: Colors.white, size: 24),
            ),
            const SizedBox(height: 16),
            Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 4),
            Text(isOn ? "Allumée" : "Éteinte",
                style: TextStyle(color: isOn ? color : Colors.grey, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}