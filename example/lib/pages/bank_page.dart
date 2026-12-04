import 'package:flutter/material.dart';

class BankPage extends StatelessWidget {
  const BankPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bank')),
      backgroundColor: Colors.black,
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: TextField(style: TextStyle(color: Colors.white)),
        ),
      ),
    );
  }
}
