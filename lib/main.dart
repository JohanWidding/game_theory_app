import 'package:flutter/material.dart';
import 'screens/home_screen.dart';
import 'screens/nash_equilibrium_screen.dart';
import 'screens/prisoners_dilemma_screen.dart';
import 'screens/expected_value_screen.dart';
import 'screens/zero_sum_screen.dart';
import 'screens/english_auction_screen.dart';

void main() {
  runApp(const GameTheoryApp());
}

class GameTheoryApp extends StatelessWidget {
  const GameTheoryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Game Theory',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
      routes: {
        '/nash': (_) => const NashEquilibriumScreen(),
        '/prisoners': (_) => const PrisonersDilemmaScreen(),
        '/expected-value': (_) => const ExpectedValueScreen(),
        '/zero-sum': (_) => const ZeroSumScreen(),
        '/english-auction': (_) => const EnglishAuctionScreen(),
      },
    );
  }
}
