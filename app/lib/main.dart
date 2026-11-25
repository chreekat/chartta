import 'package:flutter/material.dart';

void main() => runApp(const CharttaApp());

class CharttaApp extends StatelessWidget {
  const CharttaApp({super.key});

  @override
  Widget build(BuildContext context) => const MaterialApp(
    title: 'chartta',
    home: Scaffold(backgroundColor: Colors.black),
  );
}
