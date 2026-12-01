import 'package:flutter/material.dart';

/// Chat/komunitas tidak ada di skema 10 tabel dan di PPT Basis Data,
/// jadi fiturnya dibuang. Halaman ini hanya penampung agar rute lama
/// ('/chat') tidak error.
class ChatPage extends StatelessWidget {
  final String? conversationId;

  const ChatPage({super.key, this.conversationId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chat')),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Fitur chat dan komunitas tidak tersedia pada versi MySQL.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
