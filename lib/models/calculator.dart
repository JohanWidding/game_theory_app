import 'package:flutter/material.dart';

class CalculatorEntry {
  final String title;
  final String description;
  final IconData icon;
  final String route;

  const CalculatorEntry({
    required this.title,
    required this.description,
    required this.icon,
    required this.route,
  });
}

const List<CalculatorEntry> calculators = [
  CalculatorEntry(
    title: 'Nash Equilibrium',
    description: 'Find pure and mixed strategy Nash equilibria in a 2×2 game',
    icon: Icons.grid_4x4,
    route: '/nash',
  ),
  CalculatorEntry(
    title: "Prisoner's Dilemma",
    description: 'Analyze cooperate/defect payoffs and identify the social dilemma',
    icon: Icons.people,
    route: '/prisoners',
  ),
  CalculatorEntry(
    title: 'Expected Value',
    description: 'Compute expected payoffs for mixed strategy profiles',
    icon: Icons.calculate,
    route: '/expected-value',
  ),
  CalculatorEntry(
    title: 'Zero-Sum / Minimax',
    description: 'Find saddle points and minimax strategies in zero-sum games',
    icon: Icons.balance,
    route: '/zero-sum',
  ),
  CalculatorEntry(
    title: 'English Auction',
    description: 'Bid against AI opponents — find the dominant strategy for open ascending auctions',
    icon: Icons.gavel,
    route: '/english-auction',
  ),
];
