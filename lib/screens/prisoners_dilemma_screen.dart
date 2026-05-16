import 'package:flutter/material.dart';

class PrisonersDilemmaScreen extends StatefulWidget {
  const PrisonersDilemmaScreen({super.key});

  @override
  State<PrisonersDilemmaScreen> createState() => _PrisonersDilemmaScreenState();
}

class _PrisonersDilemmaScreenState extends State<PrisonersDilemmaScreen> {
  // Standard PD payoffs: T > R > P > S
  final _tCtrl = TextEditingController(text: '5'); // Temptation
  final _rCtrl = TextEditingController(text: '3'); // Reward
  final _pCtrl = TextEditingController(text: '1'); // Punishment
  final _sCtrl = TextEditingController(text: '0'); // Sucker

  double _t = 5, _r = 3, _p = 1, _s = 0;
  String _result = '';
  bool _analyzed = false;

  @override
  void dispose() {
    _tCtrl.dispose();
    _rCtrl.dispose();
    _pCtrl.dispose();
    _sCtrl.dispose();
    super.dispose();
  }

  void _analyze() {
    final t = double.tryParse(_tCtrl.text) ?? 0;
    final r = double.tryParse(_rCtrl.text) ?? 0;
    final p = double.tryParse(_pCtrl.text) ?? 0;
    final s = double.tryParse(_sCtrl.text) ?? 0;

    final sb = StringBuffer();

    final isValidPD = t > r && r > p && p > s;
    sb.writeln(isValidPD
        ? '✓ Valid Prisoner\'s Dilemma (T > R > P > S)'
        : '✗ Not a standard PD — requires T > R > P > S');
    sb.writeln();

    // Dominant strategy analysis
    final defectDominates = t > r && p > s;
    sb.writeln('Dominant Strategies:');
    if (defectDominates) {
      sb.writeln('  Defect strictly dominates Cooperate for both players.');
      sb.writeln('  Regardless of the other\'s choice, each player does better by defecting.');
    } else {
      sb.writeln('  No strictly dominant strategy (payoffs do not satisfy T > R and P > S).');
    }
    sb.writeln();

    // Nash Equilibrium
    sb.writeln('Nash Equilibrium: (Defect, Defect)');
    sb.writeln('  Each player receives: $p');
    sb.writeln();

    // Pareto analysis
    if (r > p) {
      sb.writeln('Social Dilemma:');
      sb.writeln('  Mutual cooperation (C, C) yields → each gets $r');
      sb.writeln('  Nash outcome (D, D) yields → each gets $p');
      sb.writeln('  Rational self-interest leads to a Pareto-inferior outcome.');
    }

    setState(() {
      _t = t;
      _r = r;
      _p = p;
      _s = s;
      _result = sb.toString().trim();
      _analyzed = true;
    });
  }

  Widget _payoffInput(String label, String description, TextEditingController ctrl) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RichText(
          text: TextSpan(
            style: DefaultTextStyle.of(context).style,
            children: [
              TextSpan(text: label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              TextSpan(text: ' — $description', style: const TextStyle(color: Colors.grey, fontSize: 13)),
            ],
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: 100,
          child: TextField(
            controller: ctrl,
            keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
            textAlign: TextAlign.center,
            decoration: const InputDecoration(
              isDense: true,
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            ),
          ),
        ),
      ],
    );
  }

  Widget _matrixCell(String text, {Color? bg, bool bold = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Center(
        child: Text(
          text,
          style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal),
        ),
      ),
    );
  }

  Widget _buildMatrix() {
    final fmtT = _t % 1 == 0 ? _t.toInt().toString() : _t.toString();
    final fmtR = _r % 1 == 0 ? _r.toInt().toString() : _r.toString();
    final fmtP = _p % 1 == 0 ? _p.toInt().toString() : _p.toString();
    final fmtS = _s % 1 == 0 ? _s.toInt().toString() : _s.toString();

    return Column(
      children: [
        Row(children: [
          const SizedBox(width: 90),
          Expanded(child: _matrixCell('Cooperate', bold: true)),
          Expanded(child: _matrixCell('Defect', bold: true)),
        ]),
        Row(children: [
          SizedBox(width: 90, child: _matrixCell('Cooperate', bold: true)),
          Expanded(child: _matrixCell('($fmtR, $fmtR)', bg: Colors.green.shade50)),
          Expanded(child: _matrixCell('($fmtS, $fmtT)')),
        ]),
        Row(children: [
          SizedBox(width: 90, child: _matrixCell('Defect', bold: true)),
          Expanded(child: _matrixCell('($fmtT, $fmtS)')),
          Expanded(child: _matrixCell('($fmtP, $fmtP)', bg: Colors.orange.shade50)),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text("Prisoner's Dilemma")),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Payoff Values', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('Standard PD requires T > R > P > S', style: theme.textTheme.bodySmall),
            const SizedBox(height: 16),
            _payoffInput('T', 'Temptation (defect while other cooperates)', _tCtrl),
            const SizedBox(height: 12),
            _payoffInput('R', 'Reward (both cooperate)', _rCtrl),
            const SizedBox(height: 12),
            _payoffInput('P', 'Punishment (both defect)', _pCtrl),
            const SizedBox(height: 12),
            _payoffInput('S', "Sucker's payoff (cooperate while other defects)", _sCtrl),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: _analyze, child: const Text('Analyze')),
            ),
            if (_analyzed) ...[
              const SizedBox(height: 24),
              Text('Payoff Matrix (P1, P2)', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              _buildMatrix(),
              const SizedBox(height: 4),
              Text('Green = Pareto optimal  •  Orange = Nash Equilibrium',
                  style: theme.textTheme.bodySmall?.copyWith(color: Colors.grey)),
              const SizedBox(height: 20),
              Card(
                color: theme.colorScheme.surfaceContainerLow,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Analysis', style: theme.textTheme.titleSmall),
                      const SizedBox(height: 8),
                      Text(_result),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
