import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';

enum _Phase { setup, opening, bidding, ended }

enum _AIType { matematikeren, strategen, emosjonelle }

// ── Shared top-level helpers ───────────────────────────────────────────────

double _minInc(double bid) {
  if (bid < 600000) return 10000;
  if (bid < 2000000) return 25000;
  if (bid < 5000000) return 50000;
  if (bid < 8000000) return 100000;
  return 200000;
}

double _r10k(double v) => (v / 10000).round() * 10000.0;

// ── Hourly response-time profiles ─────────────────────────────────────────
// One multiplier per hour (0-23). >1.0 = slower, <1.0 = faster.

const List<double> _kRespMatematikeren = [
  1.2, 1.3, 1.4, 1.4, 1.3, 1.1, // 00-05 night
  0.9, 0.8, 0.75, 0.7, 0.7, 0.75, // 06-11 morning focus
  0.8, 0.85, 0.9, 0.95, 1.0, 1.05, // 12-17 afternoon
  1.1, 1.2, 1.3, 1.3, 1.2, 1.1, // 18-23 evening wind-down
];

const List<double> _kRespStrategen = [
  1.2, 1.3, 1.4, 1.4, 1.2, 0.9, // 00-05 night → pre-dawn alert
  0.6, 0.5, 0.55, 0.65, 0.75, 0.85, // 06-11 morning rush
  1.0, 1.1, 1.2, 1.4, 1.6, 1.7, // 12-17 slowing
  1.6, 1.5, 1.4, 1.3, 1.2, 1.2, // 18-23 evening
];

const List<double> _kRespEmosjonelle = [
  1.6, 1.7, 1.8, 1.8, 1.7, 1.5, // 00-05 night sluggish
  1.3, 1.1, 0.9, 0.8, 0.7, 0.65, // 06-11 warming up
  0.6, 0.55, 0.5, 0.45, 0.4, 0.45, // 12-17 peak excitement
  0.5, 0.6, 0.7, 0.9, 1.1, 1.3, // 18-23 cooling down
];

// ── Hourly endurance profiles ──────────────────────────────────────────────
// Positive = regen, negative = drain. Scaled by 0.15 per tick.

const List<double> _kUtholdMatematikeren = [
  0.3, 0.4, 0.4, 0.4, 0.3, 0.1, // 00-05 night regen
  -0.1, -0.1, -0.2, -0.2, -0.1, -0.1, // 06-11 slight drain
  -0.2, -0.2, -0.1, -0.1, -0.1, 0.0, // 12-17 afternoon
  0.1, 0.2, 0.2, 0.3, 0.3, 0.3, // 18-23 evening regen
];

const List<double> _kUtholdStrategen = [
  0.4, 0.5, 0.5, 0.5, 0.4, 0.2, // 00-05 strong night regen
  -0.1, -0.3, -0.4, -0.3, -0.2, -0.2, // 06-11 morning burn
  -0.3, -0.3, -0.2, -0.1, 0.0, 0.1, // 12-17 recovering
  0.2, 0.3, 0.4, 0.4, 0.4, 0.4, // 18-23 evening regen
];

const List<double> _kUtholdEmosjonelle = [
  0.2, 0.3, 0.4, 0.4, 0.3, 0.1, // 00-05 night regen
  -0.1, -0.2, -0.3, -0.5, -0.6, -0.7, // 06-11 drain accelerates
  -0.8, -0.7, -0.7, -0.8, -0.7, -0.5, // 12-17 intense drain at peak
  -0.3, -0.1, 0.1, 0.2, 0.2, 0.2, // 18-23 evening recovery
];

// ── AI decision type ───────────────────────────────────────────────────────

typedef _AiDecision = ({
  bool folds, // true = drop out
  int thinkGameMinutes, // delay before responding (unused when folding)
  double bidJump, // amount to add above current bid
});

// ── Per-type decision functions ────────────────────────────────────────────

_AiDecision _decideMatematikerens({
  required double prisantydning,
  required double value,
  required double maxBid,
  required double currentBid,
  required double pctIncrease,
  required double absIncrease,
  required double utholdenhet,
  required int timeOfDay,
  required List<double> responseProfile,
  required List<double> utholdenhetProfile,
  required Random rng,
}) {
  final minIncrement = _minInc(currentBid);

  // Budget check: rational — stops when the next bid would exceed max.
  if (maxBid < currentBid + minIncrement) {
    return (folds: true, thinkGameMinutes: 0, bidJump: 0);
  }

  // Intimidation: low sensitivity 3–8 %.
  if (absIncrease > 0) {
    final mult = absIncrease / minIncrement;
    if (mult >= 2.0) {
      final scale = mult >= 4.0 ? 1.5 : 1.0;
      final base = 0.03 + rng.nextDouble() * 0.05;
      if (rng.nextDouble() < (base * scale).clamp(0.0, 0.6)) {
        return (folds: true, thinkGameMinutes: 0, bidJump: 0);
      }
    }
  }

  // Think time: methodical 16–40 game minutes, adjusted by hour and fatigue.
  final base = 16 + rng.nextInt(25);
  final respMod = responseProfile[timeOfDay];
  final uthDelta = utholdenhetProfile[timeOfDay];
  final effUth = (utholdenhet + uthDelta * 0.15).clamp(0.0, 1.0);
  final fatigue = effUth < 0.3 ? 1.6 : effUth < 0.5 ? 1.2 : 1.0;
  final think = (base * respMod * fatigue).round().clamp(1, 150);

  return (folds: false, thinkGameMinutes: think, bidJump: minIncrement);
}

_AiDecision _decideStrategen({
  required double prisantydning,
  required double value,
  required double maxBid,
  required double currentBid,
  required double pctIncrease,
  required double absIncrease,
  required double utholdenhet,
  required int timeOfDay,
  required List<double> responseProfile,
  required List<double> utholdenhetProfile,
  required Random rng,
}) {
  final minIncrement = _minInc(currentBid);

  // Rational stop.
  if (maxBid < currentBid + minIncrement) {
    return (folds: true, thinkGameMinutes: 0, bidJump: 0);
  }

  // Intimidation: medium 8–18 % — strategic tactical withdrawal.
  if (absIncrease > 0) {
    final mult = absIncrease / minIncrement;
    if (mult >= 2.0) {
      final scale = mult >= 4.0 ? 1.5 : 1.0;
      final base = 0.08 + rng.nextDouble() * 0.10;
      if (rng.nextDouble() < (base * scale).clamp(0.0, 0.6)) {
        return (folds: true, thinkGameMinutes: 0, bidJump: 0);
      }
    }
  }

  // Think time: snap (60 %) or deliberate (40 %), shaped by hour and fatigue.
  final roll = rng.nextDouble();
  final base = roll < 0.60 ? 5 + rng.nextInt(11) : 20 + rng.nextInt(21);
  final respMod = responseProfile[timeOfDay];
  final uthDelta = utholdenhetProfile[timeOfDay];
  final effUth = (utholdenhet + uthDelta * 0.15).clamp(0.0, 1.0);
  final fatigue = effUth < 0.3 ? 1.6 : effUth < 0.5 ? 1.2 : 1.0;
  final think = (base * respMod * fatigue).round().clamp(1, 120);

  // Aggressive jump: 2–5 × minimum increment.
  final jump = minIncrement * (2 + rng.nextInt(4));

  return (folds: false, thinkGameMinutes: think, bidJump: jump);
}

_AiDecision _decideEmosjonelle({
  required double prisantydning,
  required double value,
  required double maxBid,
  required double currentBid,
  required double pctIncrease,
  required double absIncrease,
  required double utholdenhet,
  required int timeOfDay,
  required List<double> responseProfile,
  required List<double> utholdenhetProfile,
  required Random rng,
}) {
  final minIncrement = _minInc(currentBid);

  // Budget check (threshold already reflects emotional stretch above value).
  if (maxBid < currentBid + minIncrement) {
    return (folds: true, thinkGameMinutes: 0, bidJump: 0);
  }

  // Intimidation: high 15–35 % — easily spooked.
  if (absIncrease > 0) {
    final mult = absIncrease / minIncrement;
    if (mult >= 2.0) {
      final scale = mult >= 4.0 ? 1.5 : 1.0;
      final base = 0.15 + rng.nextDouble() * 0.20;
      if (rng.nextDouble() < (base * scale).clamp(0.0, 0.6)) {
        return (folds: true, thinkGameMinutes: 0, bidJump: 0);
      }
    }
  }

  // Think time: impulsive (30 %), agonising (30 %), or normal (40 %).
  final roll = rng.nextDouble();
  final base = roll < 0.30
      ? 2 + rng.nextInt(9) // impulsive: 2–10 min → 2–10 s real
      : roll < 0.60
          ? 60 + rng.nextInt(61) // agonising: 60–120 min → 60–120 s real
          : 10 + rng.nextInt(21); // normal: 10–30 min
  final respMod = responseProfile[timeOfDay];
  final uthDelta = utholdenhetProfile[timeOfDay];
  final effUth = (utholdenhet + uthDelta * 0.15).clamp(0.0, 1.0);
  final fatigue = effUth < 0.3 ? 1.6 : effUth < 0.5 ? 1.2 : 1.0;
  final think = (base * respMod * fatigue).round().clamp(1, 180);

  // Bid size: usually minimum, impulsive 2–3 × jump 25 % of the time.
  final jump = rng.nextDouble() < 0.25
      ? minIncrement * (2 + rng.nextInt(2))
      : minIncrement;

  return (folds: false, thinkGameMinutes: think, bidJump: jump);
}

// ──────────────────────────────────────────────────────────────────────────

class EnglishAuctionScreen extends StatefulWidget {
  const EnglishAuctionScreen({super.key});

  @override
  State<EnglishAuctionScreen> createState() => _EnglishAuctionScreenState();
}

class _EnglishAuctionScreenState extends State<EnglishAuctionScreen> {
  // Set at auction start; vary every game.
  double _askingPrice = 4000000;
  double _reservePrice = 3200000;
  double _step = 50000; // base bid increment, scales with price

  _Phase _phase = _Phase.setup;
  int _numAI = 3;

  // Player
  double _playerValue = 0;
  double _playerMaxBid = 0;
  bool _playerBidAboveValue = false;

  // AI — base value is what they privately "think" the property is worth.
  // Effective budget (threshold) can differ significantly by personality.
  List<double> _aiBaseValues = [];
  List<_AIType> _aiType = [];
  List<double> _aiThresholds = []; // effective max bid, pre-computed at start
  List<bool> _aiActive = [];
  List<double> _aiDropPrices = []; // bid price when dropped, -1 if still in

  // Auction state
  double _currentBid = 0;
  int _currentBidder = -1; // 0 = player, 1..N = AI index
  final List<String> _log = [];
  int _winner = -1;
  bool _openingRejected = false;
  int _currentBidMinutes = 0; // game time when the current bid was placed

  // Opening countdown (real-time 10 s)
  Timer? _openingTimer;
  int _secondsLeft = 10;

  // Game clock: 0.5 real seconds = 1 game minute
  int _gameMinutes = 600;
  Timer? _clockTimer;
  // Board countdown: game minute when current bid expires if unchallenged.
  int _bidDeadlineMinutes = 0;
  bool _fastForward = false; // true after player drops — plays out at high speed

  // Per-AI independent think timers (each AI listens to every bid).
  List<Timer?> _aiTimers = [];
  bool get _anyAiThinking => _aiTimers.any((t) => t != null);

  // Maks tak (financing ceiling)
  double _playerMaxRoof = 0;
  List<double> _aiEndurance = []; // 0.0–1.0
  List<int> _aiDeadline = []; // game minute when AI gives up
  int _auctionStartMinute = 0;
  int _auctionEndMinute = 0;
  double _lastBidJump = 0; // increment of the most recent bid (used for intimidation)

  // History for the results chart.
  List<({int minute, double amount, int bidder})> _bidHistory = [];
  List<({int minute, int participant})> _dropHistory = [];

  // Bid UI state
  String _bidRejection = '';
  bool _showCustomBid = false;
  final _customBidCtrl = TextEditingController();

  final _scrollCtrl = ScrollController();
  final _rng = Random();

  @override
  void dispose() {
    _openingTimer?.cancel();
    _clockTimer?.cancel();
    for (final t in _aiTimers) { t?.cancel(); }
    _scrollCtrl.dispose();
    _customBidCtrl.dispose();
    super.dispose();
  }

  // ── Helpers ──────────────────────────────────────────────────────────────

  String _kr(double v) {
    final s = v.toInt().toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(' ');
      buf.write(s[i]);
    }
    return '${buf.toString()} kr';
  }

  double _roundBid(double v) => _r10k(v);

  String _gameTime() {
    final h = _gameMinutes ~/ 60;
    final m = _gameMinutes % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  // Acceptance deadline = 1 game hour (60 min) after the bid was placed.
  String _akseptfrist(int bidMinutes) {
    final total = bidMinutes + 60;
    final h = total ~/ 60;
    final m = total % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  // Asking price: 60 % in [3–5 M], 25 % in [5–7 M], 15 % in [7–10 M]. Rounded to 250 k.
  double _randomAskingPrice() {
    final r = _rng.nextDouble();
    double lo, hi;
    if (r < 0.60) { lo = 3000000; hi = 5000000; }
    else if (r < 0.85) { lo = 5000000; hi = 7000000; }
    else { lo = 7000000; hi = 10000000; }
    return ((lo + _rng.nextDouble() * (hi - lo)) / 250000).round() * 250000.0;
  }

  // AI private value: 70–140 % of asking price, rounded to 10 000.
  double _randVal() {
    final lo = _roundBid(_askingPrice * 0.70);
    final hi = _roundBid(_askingPrice * 1.40);
    final steps = ((hi - lo) / _step).floor().clamp(0, 9999);
    return lo + _rng.nextInt(steps + 1) * _step;
  }

  _AIType _randomType() => _AIType.values[_rng.nextInt(3)];

  // Pre-compute each AI's effective budget based on personality.
  double _computeThreshold(int i) {
    final base = _aiBaseValues[i];
    return switch (_aiType[i]) {
      // Stops exactly at their rational valuation.
      _AIType.matematikeren => base,
      // Rational — stops exactly at their valuation like Matematikeren.
      _AIType.strategen => base,
      // Emotionally stretches 20–40 % above their financing estimate.
      _AIType.emosjonelle => _roundBid(base * (1.20 + _rng.nextDouble() * 0.20)),
    };
  }

  // Reset the board countdown: 90 game min normally, 15 in fast-forward (300 ms real).
  void _resetDeadline() =>
      _bidDeadlineMinutes = _gameMinutes + (_fastForward ? 15 : 90);

  // Minimum valid bid increment at the current price level.
  double _minIncrement() => _minInc(_currentBid);

  // Dispatch to the per-type decision function with current auction state.
  _AiDecision _callAiDecision(int i) {
    final hour = (_gameMinutes ~/ 60) % 24;
    final pct = _askingPrice > 0 ? _lastBidJump / _askingPrice * 100 : 0.0;
    return switch (_aiType[i]) {
      _AIType.matematikeren => _decideMatematikerens(
        prisantydning: _askingPrice, value: _aiBaseValues[i],
        maxBid: _aiThresholds[i], currentBid: _currentBid,
        pctIncrease: pct, absIncrease: _lastBidJump,
        utholdenhet: _aiEndurance[i], timeOfDay: hour,
        responseProfile: _kRespMatematikeren,
        utholdenhetProfile: _kUtholdMatematikeren, rng: _rng,
      ),
      _AIType.strategen => _decideStrategen(
        prisantydning: _askingPrice, value: _aiBaseValues[i],
        maxBid: _aiThresholds[i], currentBid: _currentBid,
        pctIncrease: pct, absIncrease: _lastBidJump,
        utholdenhet: _aiEndurance[i], timeOfDay: hour,
        responseProfile: _kRespStrategen,
        utholdenhetProfile: _kUtholdStrategen, rng: _rng,
      ),
      _AIType.emosjonelle => _decideEmosjonelle(
        prisantydning: _askingPrice, value: _aiBaseValues[i],
        maxBid: _aiThresholds[i], currentBid: _currentBid,
        pctIncrease: pct, absIncrease: _lastBidJump,
        utholdenhet: _aiEndurance[i], timeOfDay: hour,
        responseProfile: _kRespEmosjonelle,
        utholdenhetProfile: _kUtholdEmosjonelle, rng: _rng,
      ),
    };
  }

  String _typeLabel(int i) => switch (_aiType[i]) {
        _AIType.matematikeren => 'Matematikeren',
        _AIType.strategen => 'Strategen',
        _AIType.emosjonelle => 'Den emosjonelle',
      };

  // ── Auction setup ─────────────────────────────────────────────────────────

  void _startAuction() {
    _openingTimer?.cancel();
    _clockTimer?.cancel();
    for (int i = 0; i < _aiTimers.length; i++) { _aiTimers[i]?.cancel(); _aiTimers[i] = null; }

    // Randomise property each game.
    _askingPrice = _randomAskingPrice();
    _reservePrice = (_askingPrice * 0.80 / 50000).round() * 50000.0;
    // Bid step scales with property price.
    _step = _askingPrice < 5000000 ? 50000
          : _askingPrice < 7000000 ? 100000
          : 250000;

    // Player value: 75–125 % of asking, always >= reserve so they can bid.
    final pvLo = _roundBid(max(_reservePrice, _askingPrice * 0.75));
    final pvHi = _roundBid(_askingPrice * 1.25);
    final playerSteps = ((pvHi - pvLo) / _step).floor().clamp(0, 9999);
    _playerValue = pvLo + _rng.nextInt(playerSteps + 1) * _step;
    _playerMaxBid = 0;
    _playerBidAboveValue = false;
    // Player maks tak: 8–20 % above private value, rounded to 10 000.
    _playerMaxRoof = _roundBid(_playerValue * (1.08 + _rng.nextDouble() * 0.12));

    _aiBaseValues = List.generate(_numAI, (_) => _randVal());
    _aiType = List.generate(_numAI, (_) => _randomType());
    _aiThresholds = List.generate(_numAI, (i) => _computeThreshold(i));
    _aiActive = List.filled(_numAI, true);
    _aiDropPrices = List.filled(_numAI, -1);
    _aiEndurance = List.generate(_numAI, (_) => 0.35 + _rng.nextDouble() * 0.65);
    _aiTimers = List.filled(_numAI, null);

    _currentBid = 0;
    _currentBidder = -1;
    _currentBidMinutes = 0;
    _log.clear();
    _winner = -1;
    _openingRejected = false;
    _bidRejection = '';
    _showCustomBid = false;
    _customBidCtrl.clear();
    _fastForward = false;
    _auctionEndMinute = 0;
    _lastBidJump = 0;
    _bidHistory = [];
    _dropHistory = [];

    _gameMinutes = 540 + _rng.nextInt(61); // 09:00–10:00 random start
    _auctionStartMinute = _gameMinutes;
    _aiDeadline = List.generate(
        _numAI, (i) => _auctionStartMinute + (_aiEndurance[i] * 720).round());
    _clockTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!mounted) return;
      setState(() {
        _gameMinutes++;
        if (_phase == _Phase.bidding && _gameMinutes >= _bidDeadlineMinutes) {
          _endAuction();
        }
      });
    });

    _phase = _Phase.opening;
    _log.add('Eiendommen legges ut — prisantydning ${_kr(_askingPrice)}.');
    _log.add('${_numAI + 1} budgivere. Du har 10 sekunder til å åpne budrunden.');
    _startOpeningCountdown();
    setState(() {});
  }

  void _startOpeningCountdown() {
    _secondsLeft = 10;
    _openingTimer?.cancel();
    _openingTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) { t.cancel(); return; }
      if (_secondsLeft <= 1) {
        t.cancel();
        _aiOpensAuction();
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  void _aiOpensAuction() {
    final opener = _rng.nextInt(_numAI);
    _currentBid = _reservePrice;
    _currentBidder = opener + 1;
    _openingRejected = false;
    _currentBidMinutes = _gameMinutes;
    _lastBidJump = 0; // opening at reserve is not an aggressive move
    _bidHistory.add((minute: _gameMinutes, amount: _reservePrice, bidder: opener + 1));
    _log.add('AI ${opener + 1} åpner med ${_kr(_reservePrice)}. Akseptfrist: ${_akseptfrist(_currentBidMinutes)}.');
    _phase = _Phase.bidding;
    _resetDeadline();
    _dropPassiveAIs();
    _scheduleAllAiResponses();
    setState(() {});
    _scrollToBottom();
  }

  // ── Opening bid ───────────────────────────────────────────────────────────

  void _submitOpeningBid(double amount) {
    if (amount < _reservePrice) {
      setState(() => _openingRejected = true);
      _log.add('Bud ${_kr(amount)} ble avvist av selger.');
      return;
    }
    _openingTimer?.cancel();
    _openingRejected = false;
    _lastBidJump = amount - _reservePrice; // excess above reserve — triggers intimidation if high
    _currentBid = amount;
    _currentBidder = 0;
    if (amount > _playerValue) _playerBidAboveValue = true;
    _playerMaxBid = amount;
    _currentBidMinutes = _gameMinutes;
    _bidHistory.add((minute: _gameMinutes, amount: amount, bidder: 0));
    _log.add('Du åpner budrunden med ${_kr(amount)}. Akseptfrist: ${_akseptfrist(_currentBidMinutes)}.');
    _phase = _Phase.bidding;
    _resetDeadline();
    _dropPassiveAIs();
    _scheduleAllAiResponses();
    setState(() {});
    _scrollToBottom();
  }

  // ── Bidding phase ─────────────────────────────────────────────────────────

  void _tryPlayerBid(double totalBid) {
    totalBid = _roundBid(totalBid);
    final increment = totalBid - _currentBid;
    // 1 kr bids are a joke and rejected by the broker.
    if (increment == 1) {
      setState(() => _bidRejection = 'Useriøst bud — ikke akseptert av megler.');
      return;
    }
    final min = _minIncrement();
    if (increment < min) {
      setState(() => _bidRejection = 'Minste budøkning er ${_kr(min)} ved dette prisnivået.');
      return;
    }
    if (totalBid > _playerMaxRoof) {
      setState(() => _bidRejection = 'Budet overskrider maks tak (${_kr(_playerMaxRoof)}). Du kan ikke by mer.');
      return;
    }
    _bidRejection = '';
    _showCustomBid = false;
    _customBidCtrl.clear();
    _lastBidJump = increment;
    _currentBid = totalBid;
    _currentBidder = 0;
    if (totalBid > _playerValue) _playerBidAboveValue = true;
    _playerMaxBid = totalBid;
    _currentBidMinutes = _gameMinutes;
    _bidHistory.add((minute: _gameMinutes, amount: totalBid, bidder: 0));
    _log.add('Du byr ${_kr(totalBid)}. Akseptfrist: ${_akseptfrist(_currentBidMinutes)}.');
    _resetDeadline();
    _dropPassiveAIs();
    _scheduleAllAiResponses();
    setState(() {});
    _scrollToBottom();
  }

  void _playerDropsOut() {
    _dropHistory.add((minute: _gameMinutes, participant: 0));
    _log.add('Du trekker deg. Spiller av resten i hurtigmodus…');
    setState(() {});
    _scrollToBottom();
    _enterFastForward();
  }

  void _enterFastForward() {
    // Cancel current AI timers — they'll be rescheduled at fast pace below.
    for (int i = 0; i < _aiTimers.length; i++) {
      _aiTimers[i]?.cancel();
      _aiTimers[i] = null;
    }
    _fastForward = true;

    // Speed up the game clock: 20 ms per game minute (was 500 ms).
    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(const Duration(milliseconds: 20), (_) {
      if (!mounted) return;
      setState(() {
        _gameMinutes++;
        if (_phase == _Phase.bidding && _gameMinutes >= _bidDeadlineMinutes) {
          _endAuction();
        }
      });
    });

    // Reschedule all AI responses at fast pace.
    _scheduleAllAiResponses();
  }

  void _dropPassiveAIs() {
    for (int i = 0; i < _numAI; i++) {
      if (!_aiActive[i]) continue;
      if (_aiDeadline.isNotEmpty && _gameMinutes >= _aiDeadline[i]) {
        _aiActive[i] = false;
        _aiDropPrices[i] = _currentBid;
        _dropHistory.add((minute: _gameMinutes, participant: i + 1));
        if (_aiTimers.isNotEmpty) { _aiTimers[i]?.cancel(); _aiTimers[i] = null; }
        continue;
      }
      if ((i + 1) != _currentBidder && _currentBid >= _aiThresholds[i]) {
        _aiActive[i] = false;
        _aiDropPrices[i] = _currentBid;
        _dropHistory.add((minute: _gameMinutes, participant: i + 1));
        if (_aiTimers.isNotEmpty) { _aiTimers[i]?.cancel(); _aiTimers[i] = null; }
      }
    }
  }

  // Each AI gets its own independent timer after every bid —
  // the first to fire wins that round; others re-evaluate when rescheduled.
  void _scheduleAllAiResponses() {
    for (int i = 0; i < _aiTimers.length; i++) {
      _aiTimers[i]?.cancel();
      _aiTimers[i] = null;
    }
    int staggerMs = 0;
    for (int i = 0; i < _numAI; i++) {
      if (!_aiActive[i]) continue;
      if ((i + 1) == _currentBidder) continue;
      if (_aiDeadline.isNotEmpty && _gameMinutes >= _aiDeadline[i]) continue;

      final decision = _callAiDecision(i);
      if (decision.folds) {
        // Intimidated or budget-blocked — drop immediately.
        _aiActive[i] = false;
        _aiDropPrices[i] = _currentBid;
        _dropHistory.add((minute: _gameMinutes, participant: i + 1));
        continue;
      }

      final int delayMs;
      if (_fastForward) {
        staggerMs += 100 + _rng.nextInt(150);
        delayMs = staggerMs;
      } else {
        delayMs = decision.thinkGameMinutes * 1000;
      }
      final idx = i;
      _aiTimers[i] = Timer(Duration(milliseconds: delayMs), () {
        _aiTimers[idx] = null;
        _aiConsiderBid(idx);
      });
    }
  }

  void _aiConsiderBid(int i) {
    if (!mounted || _phase != _Phase.bidding) return;
    if (!_aiActive[i]) return;
    if ((i + 1) == _currentBidder) return;

    // Deadline check at fire time.
    if (_aiDeadline.isNotEmpty && _gameMinutes >= _aiDeadline[i]) {
      _aiActive[i] = false;
      _aiDropPrices[i] = _currentBid;
      _dropHistory.add((minute: _gameMinutes, participant: i + 1));
      setState(() {});
      return;
    }

    // Re-evaluate with current state — bid may have moved since scheduling.
    final decision = _callAiDecision(i);
    if (decision.folds || decision.bidJump <= 0) {
      _aiActive[i] = false;
      _aiDropPrices[i] = _currentBid;
      _dropHistory.add((minute: _gameMinutes, participant: i + 1));
      setState(() {});
      return;
    }

    // Place the bid: rounded to 10 000, capped at effective budget.
    final prevBid = _currentBid;
    var newBid = _roundBid(_currentBid + decision.bidJump);
    if (newBid > _aiThresholds[i]) newBid = _aiThresholds[i];
    if (newBid < prevBid + _minIncrement()) {
      _aiActive[i] = false;
      _aiDropPrices[i] = prevBid;
      _dropHistory.add((minute: _gameMinutes, participant: i + 1));
      setState(() {});
      return;
    }
    _lastBidJump = newBid - prevBid;
    _currentBid = newBid;
    _currentBidder = i + 1;
    _currentBidMinutes = _gameMinutes;
    _bidHistory.add((minute: _gameMinutes, amount: _currentBid, bidder: i + 1));
    _log.add('AI ${i + 1} (${_typeLabel(i)}) byr ${_kr(_currentBid)}. Akseptfrist: ${_akseptfrist(_currentBidMinutes)}.');
    _resetDeadline();
    _dropPassiveAIs();
    _scheduleAllAiResponses();
    setState(() {});
    _scrollToBottom();
  }

  void _endAuction() {
    if (_phase != _Phase.bidding) return;
    _winner = _currentBidder;
    _auctionEndMinute = _gameMinutes;
    _clockTimer?.cancel();
    _phase = _Phase.ended;
    if (_winner == 0) {
      _log.add('🏆 Ingen motbud. Du vinner eiendommen for ${_kr(_currentBid)}!');
    } else {
      _log.add('AI $_winner vinner eiendommen for ${_kr(_currentBid)}.');
    }
    setState(() {});
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  // ── Optimality analysis ───────────────────────────────────────────────────

  ({String title, String body, Color color}) _analysisResult() {
    final v = _playerValue;
    final winBid = _currentBid;

    if (_winner == 0) {
      if (winBid <= v) {
        return (
          title: 'Optimalt spilt ✓',
          body: 'Du kjøpte eiendommen for ${_kr(winBid)}.\n'
              'Din privatverdi: ${_kr(v)}. Netto overskudd: ${_kr(v - winBid)}.\n\n'
              'Dominerende strategi: bud så lenge prisen er under din verdi.',
          color: Colors.green,
        );
      } else {
        return (
          title: 'Overbud ✗',
          body: 'Du kjøpte for ${_kr(winBid)}, men eiendommen er bare verdt ${_kr(v)} for deg.\n'
              'Nettotap: ${_kr(winBid - v)}.\n\n'
              'Optimalt: trekk deg straks budet overstiger din privatverdi.',
          color: Colors.red,
        );
      }
    } else {
      if (_playerMaxBid == 0) {
        return (
          title: 'Ingen bud lagt inn',
          body: 'Du la ikke inn noe bud. Din privatverdi var ${_kr(v)}.\n\n'
              'Optimalt: bud opp til din privatverdi for å ikke gå glipp av mulig gevinst.',
          color: Colors.orange,
        );
      } else if (_playerMaxBid < v) {
        return (
          title: 'Trakk seg for tidlig ✗',
          body: 'Ditt siste bud var ${_kr(_playerMaxBid)} — under din verdi ${_kr(v)}.\n'
              'Du kunne budt opp til ${_kr(v)} uten å tape penger.\n\n'
              'Optimalt: bud opp til din privatverdi.',
          color: Colors.orange,
        );
      } else if (_playerBidAboveValue) {
        return (
          title: 'Unødvendig risiko ⚠',
          body: 'Du bød over din privatverdi (${_kr(v)}) men trakk deg til slutt.\n'
              'Hadde du vunnet ville det blitt tap. Du slapp heldig unna.\n\n'
              'Optimalt: trekk deg straks budet overstiger din privatverdi.',
          color: Colors.amber,
        );
      } else {
        return (
          title: 'Optimalt spilt ✓',
          body: 'Du bød opp til ${_kr(_playerMaxBid)} og stoppet ved din grense (${_kr(v)}).\n'
              'Vinneren verdsatte eiendommen høyere — ingen angrer.\n\n'
              'Dette er den dominerende strategien i en budrunde.',
          color: Colors.green,
        );
      }
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final showClock = _phase == _Phase.opening || _phase == _Phase.bidding;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Budrunde'),
        actions: showClock
            ? [
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.access_time, size: 16),
                        const SizedBox(width: 4),
                        Text(
                          _gameTime(),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ]
            : null,
      ),
      body: switch (_phase) {
        _Phase.setup => _buildSetup(),
        _Phase.opening => _buildOpening(),
        _Phase.bidding => _buildBidding(),
        _Phase.ended => _buildEnded(),
      },
    );
  }

  // ── Setup ──────────────────────────────────────────────────────────────────

  Widget _buildSetup() {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _propertyCard(theme),
          const SizedBox(height: 16),
          Text('Slik fungerer det', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          const Text(
            'En eiendom selges til høystbydende. Du og AI-budgivere har ulike private verdier — '
            'bare du vet din egen.\n\n'
            'Du har 10 sekunder til å legge inn åpningsbud. Gjør du det ikke, åpner en AI budrunden. '
            'Deretter byr alle aktivt mot hverandre til ingen vil by mer.',
          ),
          const SizedBox(height: 16),
          Text('Budgivertypene du møter', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          _typeTable(theme),
          const SizedBox(height: 12),
          Card(
            color: theme.colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(Icons.lightbulb_outline, color: theme.colorScheme.onPrimaryContainer),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Dominerende strategi: bud helt opp til din privatverdi. '
                      'Trekk deg straks prisen overstiger hva eiendommen er verdt for deg.',
                      style: TextStyle(color: theme.colorScheme.onPrimaryContainer),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text('Antall AI-budgivere', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 2, label: Text('2')),
              ButtonSegment(value: 3, label: Text('3')),
              ButtonSegment(value: 4, label: Text('4')),
            ],
            selected: {_numAI},
            onSelectionChanged: (s) => setState(() => _numAI = s.first),
          ),
          const SizedBox(height: 32),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _startAuction,
              icon: const Icon(Icons.gavel),
              label: const Text('Start budrunde'),
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _typeTable(ThemeData theme) {
    const hdr = TextStyle(fontWeight: FontWeight.bold, fontSize: 12);
    const cell = TextStyle(fontSize: 12);
    const rows = [
      ('Matematikeren', 'Øker med minstebeløp, stopper nøyaktig på budsjett.', 'Kan miste drømmeboligen på målstreken.'),
      ('Strategen', 'Store hopp og korte frister for å dominere.', 'Rasjonell — gir seg nøyaktig på sin verdi, aldri over.'),
      ('Den emosjonelle', '"Må ha det" — strekker seg langt over finansieringsbeviset.', 'Risiko for økonomisk ustabilitet etter kjøpet.'),
    ];
    return Table(
      border: TableBorder.all(color: Colors.grey.shade200),
      columnWidths: const {
        0: IntrinsicColumnWidth(),
        1: FlexColumnWidth(2),
        2: FlexColumnWidth(2),
      },
      children: [
        TableRow(
          decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest),
          children: const [
            Padding(padding: EdgeInsets.all(6), child: Text('Type', style: hdr)),
            Padding(padding: EdgeInsets.all(6), child: Text('Strategi', style: hdr)),
            Padding(padding: EdgeInsets.all(6), child: Text('Svakhet', style: hdr)),
          ],
        ),
        for (final (name, strat, weak) in rows)
          TableRow(children: [
            Padding(padding: const EdgeInsets.all(6), child: Text(name, style: cell.copyWith(fontWeight: FontWeight.w600))),
            Padding(padding: const EdgeInsets.all(6), child: Text(strat, style: cell)),
            Padding(padding: const EdgeInsets.all(6), child: Text(weak, style: cell.copyWith(color: Colors.red.shade700))),
          ]),
      ],
    );
  }

  Widget _propertyCard(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Text('🏠', style: TextStyle(fontSize: 32)),
            const SizedBox(width: 16),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Eiendom til salgs', style: theme.textTheme.titleMedium),
                Text('Prisantydning', style: theme.textTheme.labelSmall?.copyWith(color: Colors.grey)),
                Text(_kr(_askingPrice),
                    style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ── Opening countdown ──────────────────────────────────────────────────────

  Widget _buildOpening() {
    final theme = Theme.of(context);
    final urgent = _secondsLeft <= 3;
    // Opening bid options: reserve, reserve + 2 steps, 95 % of asking, asking price.
    final snap = _step * 2;
    final b3 = (_askingPrice * 0.95 / _step).round() * _step;
    final bids = ({_reservePrice, _reservePrice + snap, b3, _askingPrice}).toList()
      ..sort();

    return Column(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          width: double.infinity,
          color: urgent ? Colors.red.shade700 : theme.colorScheme.primary,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            children: [
              const Icon(Icons.timer, color: Colors.white),
              const SizedBox(width: 10),
              Text(
                urgent ? 'Skynd deg!' : 'Legg inn åpningsbud',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
              ),
              const Spacer(),
              Text(
                '$_secondsLeft',
                style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _propertyCard(theme),
                const SizedBox(height: 12),
                Card(
                  color: theme.colorScheme.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Text('Din privatverdi', style: theme.textTheme.labelLarge),
                          const Spacer(),
                          Text(
                            _kr(_playerValue),
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ]),
                        const SizedBox(height: 4),
                        Row(children: [
                          Text('Maks tak (finansieringsbevis)',
                              style: theme.textTheme.labelSmall?.copyWith(color: Colors.grey.shade700)),
                          const Spacer(),
                          Text(
                            _kr(_playerMaxRoof),
                            style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ]),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text('Velg åpningsbud:', style: theme.textTheme.titleMedium),
                const SizedBox(height: 12),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 2.2,
                  children: bids.map((amount) {
                    final pct = ((amount / _askingPrice - 1) * 100).round();
                    final label = pct == 0 ? 'Prisantydning' : '$pct%';
                    return OutlinedButton(
                      onPressed: () => _submitOpeningBid(amount),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(_kr(amount),
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                          Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
                        ],
                      ),
                    );
                  }).toList(),
                ),
                if (_openingRejected) ...[
                  const SizedBox(height: 14),
                  Card(
                    color: Colors.red.shade50,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Icon(Icons.cancel, color: Colors.red.shade700),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Budet ble avvist av selger. Prøv å by høyere.',
                              style: TextStyle(color: Colors.red),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  'Ikke sikker? Legg inn et bud nær prisantydningen. '
                  'For lavt åpningsbud avvises av selger.',
                  style: theme.textTheme.bodySmall?.copyWith(color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── Bidding ────────────────────────────────────────────────────────────────

  Widget _buildBidding() {
    final theme = Theme.of(context);
    final playerLeading = _currentBidder == 0;
    final min = _minIncrement();
    final roofReached = _currentBid + min > _playerMaxRoof;
    final remaining = (_bidDeadlineMinutes - _gameMinutes).clamp(0, 9999);
    final urgent = remaining <= 10;
    final countdownFrac = (remaining / 60).clamp(0.0, 1.0);
    final leadLabel = playerLeading
        ? 'Du'
        : 'AI $_currentBidder (${_typeLabel(_currentBidder - 1)})';

    return Column(
      children: [
        // ── Auction board ─────────────────────────────────────────────────
        AnimatedContainer(
          duration: const Duration(milliseconds: 400),
          width: double.infinity,
          color: playerLeading ? const Color(0xFF1B5E20) : const Color(0xFF7F0000),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Text('BUDRUNDE — LIVE',
                    style: TextStyle(color: Colors.white38, fontSize: 10, letterSpacing: 1.8)),
                const Spacer(),
                if (playerLeading)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.green.shade400,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text('DU LEDER',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2)),
                  ),
              ]),
              const SizedBox(height: 4),
              Text(_kr(_currentBid),
                  style: const TextStyle(color: Colors.white, fontSize: 30,
                      fontWeight: FontWeight.bold, letterSpacing: -0.5)),
              Text('Høyeste bud av: $leadLabel',
                  style: const TextStyle(color: Colors.white60, fontSize: 12)),
              const SizedBox(height: 10),
              Row(children: [
                Text('Akseptfrist  ${_akseptfrist(_currentBidMinutes)}',
                    style: const TextStyle(color: Colors.white38, fontSize: 11)),
                const Spacer(),
                Text(
                  urgent ? 'SISTE SJANSE  $remaining min' : 'Tid igjen  $remaining min',
                  style: TextStyle(
                    color: urgent ? Colors.red.shade300 : Colors.white60,
                    fontSize: 11,
                    fontWeight: urgent ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ]),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: countdownFrac,
                  minHeight: 5,
                  backgroundColor: Colors.white12,
                  color: urgent
                      ? Colors.red.shade400
                      : countdownFrac > 0.5
                          ? Colors.green.shade400
                          : Colors.amber.shade400,
                ),
              ),
              if (_anyAiThinking) ...[
                const SizedBox(height: 6),
                Text(
                  playerLeading
                      ? 'Venter på svar fra budgivere…'
                      : 'Budgivere vurderer…',
                  style: TextStyle(
                      color: Colors.white54,
                      fontSize: 10,
                      fontStyle: FontStyle.italic),
                ),
              ],
            ],
          ),
        ),
        // ── Private info + bidder chips ───────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
          child: Row(children: [
            Text('Din verdi: ', style: theme.textTheme.bodySmall),
            Text(_kr(_playerValue),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: _currentBid >= _playerValue
                      ? Colors.red.shade700
                      : theme.colorScheme.primary,
                )),
            const SizedBox(width: 12),
            Text('Maks tak: ', style: theme.textTheme.bodySmall),
            Text(_kr(_playerMaxRoof),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: roofReached ? Colors.red.shade700 : Colors.grey.shade700,
                )),
            if (_currentBid >= _playerValue)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Text('⚠ Over verdi!',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: Colors.red.shade700)),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              _bidderChip('Du', true, isPlayer: true),
              for (int i = 0; i < _numAI; i++)
                _bidderChip('AI ${i + 1}', _aiActive[i]),
            ],
          ),
        ),
        const Divider(height: 1),
        // ── Player action area (always visible) ───────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!playerLeading) ...[
                if (roofReached)
                  Card(
                    color: Colors.red.shade50,
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(children: [
                        Icon(Icons.block, color: Colors.red.shade700, size: 18),
                        const SizedBox(width: 8),
                        Text('Maks tak nådd — du kan ikke by mer.',
                            style: TextStyle(
                                color: Colors.red.shade700, fontSize: 13)),
                      ]),
                    ),
                  )
                else ...[
                  Text('Minste budøkning: ${_kr(min)}',
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final factor in [1, 2, 5]) ...[
                        Builder(builder: (context) {
                          final target = _roundBid(_currentBid + min * factor);
                          final inc = target - _currentBid;
                          if (target > _playerMaxRoof) return const SizedBox.shrink();
                          return _bidChip(
                            '+${_krShort(inc)}  →  ${_kr(target)}',
                            () => _tryPlayerBid(target),
                            target > _playerValue,
                          );
                        }),
                      ],
                      ActionChip(
                        avatar: const Icon(Icons.edit, size: 14),
                        label: const Text('Egensatt verdi'),
                        onPressed: () =>
                            setState(() => _showCustomBid = !_showCustomBid),
                      ),
                    ],
                  ),
                  if (_showCustomBid) ...[
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(
                        child: TextField(
                          controller: _customBidCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Totalt budbeløp (kr)',
                            isDense: true,
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                          ),
                          onSubmitted: (_) => _submitCustomBid(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                          onPressed: _submitCustomBid,
                          child: const Text('Byd')),
                    ]),
                  ],
                  if (_bidRejection.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(_bidRejection,
                        style:
                            TextStyle(color: Colors.red.shade700, fontSize: 12)),
                  ],
                ],
                const SizedBox(height: 8),
              ],
              OutlinedButton.icon(
                onPressed: _playerDropsOut,
                icon: const Icon(Icons.exit_to_app),
                label:
                    Text(playerLeading ? 'Trekk deg (du leder)' : 'Trekk deg'),
                style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12)),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        // ── Live bid log ──────────────────────────────────────────────────
        Expanded(
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade200),
              borderRadius: BorderRadius.circular(8),
            ),
            child: ListView.builder(
              controller: _scrollCtrl,
              padding: const EdgeInsets.all(12),
              itemCount: _log.length,
              itemBuilder: (context, i) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(_log[i], style: const TextStyle(fontSize: 13)),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // Compact increment label, e.g. "50 000" without "kr".
  String _krShort(double v) {
    final s = v.toInt().toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(' ');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  Widget _bidChip(String label, VoidCallback onTap, bool aboveValue) {
    return ActionChip(
      label: Text(label, style: TextStyle(color: aboveValue ? Colors.red.shade700 : null, fontSize: 12)),
      backgroundColor: aboveValue ? Colors.red.shade50 : null,
      onPressed: onTap,
    );
  }

  void _submitCustomBid() {
    final raw = _customBidCtrl.text.replaceAll(' ', '').replaceAll('.', '').replaceAll(',', '');
    final v = double.tryParse(raw);
    if (v == null) {
      setState(() => _bidRejection = 'Ugyldig beløp. Skriv inn et tall, f.eks. 4250000.');
      return;
    }
    _tryPlayerBid(v);
  }

  Widget _bidderChip(String label, bool active, {bool isPlayer = false}) {
    final theme = Theme.of(context);
    return Chip(
      label: Text(label, style: TextStyle(fontSize: 12, color: active ? null : Colors.grey)),
      avatar: Icon(active ? Icons.check_circle : Icons.cancel,
          size: 16, color: active ? Colors.green : Colors.grey),
      backgroundColor: isPlayer && active
          ? theme.colorScheme.primaryContainer
          : active
              ? null
              : Colors.grey.shade100,
      padding: const EdgeInsets.symmetric(horizontal: 4),
    );
  }

  // ── Ended ──────────────────────────────────────────────────────────────────

  Widget _buildEnded() {
    final theme = Theme.of(context);
    final result = _analysisResult();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Card(
            color: result.color.withAlpha(26),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(_winner == 0 ? Icons.emoji_events : Icons.info_outline,
                          color: result.color),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(result.title,
                            style: theme.textTheme.titleMedium?.copyWith(
                                color: result.color, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(result.body),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text('Budhistorikk', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          _buildBidChart(),
          const SizedBox(height: 20),
          Text('Avsløring — alle budgivere', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          _buildValuesTable(theme),
          const SizedBox(height: 20),
          Text('Budrunden', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade200),
              borderRadius: BorderRadius.circular(8),
            ),
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: _log
                  .map((line) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(line, style: const TextStyle(fontSize: 13)),
                      ))
                  .toList(),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => setState(() => _phase = _Phase.setup),
              icon: const Icon(Icons.replay),
              label: const Text('Ny budrunde'),
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBidChart() {
    if (_bidHistory.isEmpty) return const SizedBox.shrink();
    final amounts = _bidHistory.map((b) => b.amount).toList();
    final loRaw = amounts.reduce(min);
    final hiRaw = amounts.reduce(max);
    final minY = ((loRaw * 0.97) / 100000).floorToDouble() * 100000;
    final maxY = ((hiRaw * 1.03) / 100000).ceilToDouble() * 100000;
    final endMin = _auctionEndMinute > _auctionStartMinute
        ? _auctionEndMinute
        : _bidHistory.last.minute + 30;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          children: [
            _chartLegend('Du', _BidChartPainter.colors[0]),
            for (int i = 0; i < _numAI; i++)
              _chartLegend('AI ${i + 1}',
                  _BidChartPainter.colors[(i + 1).clamp(0, _BidChartPainter.colors.length - 1)]),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 200,
          width: double.infinity,
          child: CustomPaint(
            painter: _BidChartPainter(
              bids: _bidHistory,
              drops: _dropHistory,
              startMinute: _auctionStartMinute,
              endMinute: endMin,
              minY: minY,
              maxY: maxY,
              askingPrice: _askingPrice,
            ),
          ),
        ),
      ],
    );
  }

  Widget _chartLegend(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }

  Widget _buildValuesTable(ThemeData theme) {
    String aiOutcome(int i) {
      if (_winner == i + 1) return 'Vinner (${_kr(_currentBid)})';
      if (_aiDropPrices[i] >= 0) return 'Trakk seg (${_kr(_aiDropPrices[i])})';
      return 'Aktiv ved avslutning';
    }

    String playerOutcome() {
      if (_winner == 0) return 'Vinner (${_kr(_currentBid)})';
      if (_playerMaxBid == 0) return 'Ingen bud';
      return 'Trakk seg (siste bud ${_kr(_playerMaxBid)})';
    }

    String deadlineLabel(int i) {
      final d = _aiDeadline.isNotEmpty ? _aiDeadline[i] : 0;
      final h = d ~/ 60;
      final m = d % 60;
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
    }

    const bold = TextStyle(fontWeight: FontWeight.bold);
    const small = TextStyle(fontSize: 11, color: Colors.grey);

    return Table(
      border: TableBorder.all(color: Colors.grey.shade200),
      columnWidths: const {
        0: IntrinsicColumnWidth(),
        1: FlexColumnWidth(2),
        2: FlexColumnWidth(2),
        3: FlexColumnWidth(3),
      },
      children: [
        TableRow(
          decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest),
          children: const [
            Padding(padding: EdgeInsets.all(8), child: Text('Hvem', style: bold)),
            Padding(padding: EdgeInsets.all(8), child: Text('Verdi / maks tak', style: bold)),
            Padding(padding: EdgeInsets.all(8), child: Text('Type / utholdenhet', style: bold)),
            Padding(padding: EdgeInsets.all(8), child: Text('Resultat', style: bold)),
          ],
        ),
        TableRow(children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text('Du',
                style: TextStyle(fontWeight: _winner == 0 ? FontWeight.bold : FontWeight.normal)),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_kr(_playerValue)),
              Text('maks ${_kr(_playerMaxRoof)}', style: small),
            ]),
          ),
          const Padding(padding: EdgeInsets.all(8), child: Text('—')),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(playerOutcome(),
                style: TextStyle(color: _winner == 0 ? Colors.green : null)),
          ),
        ]),
        for (int i = 0; i < _numAI; i++)
          TableRow(children: [
            Padding(padding: const EdgeInsets.all(8), child: Text('AI ${i + 1}')),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_kr(_aiBaseValues[i])),
                Text('maks ${_kr(_aiThresholds[i])}', style: small),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_typeLabel(i)),
                if (_aiEndurance.isNotEmpty)
                  Text(
                    'uth. ${(_aiEndurance[i] * 100).round()} %  ·  frist ${deadlineLabel(i)}',
                    style: small,
                  ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(aiOutcome(i),
                  style: TextStyle(color: _winner == i + 1 ? Colors.green : null)),
            ),
          ]),
      ],
    );
  }
}

// ── Bid history chart ──────────────────────────────────────────────────────

class _BidChartPainter extends CustomPainter {
  final List<({int minute, double amount, int bidder})> bids;
  final List<({int minute, int participant})> drops;
  final int startMinute;
  final int endMinute;
  final double minY;
  final double maxY;
  final double askingPrice;

  static const List<Color> colors = [
    Color(0xFF1565C0), // player — blue
    Color(0xFFB71C1C), // AI 1 — red
    Color(0xFFE65100), // AI 2 — deep orange
    Color(0xFF2E7D32), // AI 3 — green
    Color(0xFF6A1B9A), // AI 4 — purple
  ];

  const _BidChartPainter({
    required this.bids,
    required this.drops,
    required this.startMinute,
    required this.endMinute,
    required this.minY,
    required this.maxY,
    required this.askingPrice,
  });

  static const double _lPad = 62;
  static const double _bPad = 36;
  static const double _tPad = 8;
  static const double _rPad = 8;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width - _lPad - _rPad;
    final h = size.height - _tPad - _bPad;
    final xRange = max(endMinute - startMinute, 1).toDouble();
    final yRange = max(maxY - minY, 1.0);

    double xOf(int min) => _lPad + (min - startMinute) / xRange * w;
    double yOf(double val) => _tPad + h - (val - minY) / yRange * h;

    // Horizontal grid lines + Y labels
    final gridPaint = Paint()..color = const Color(0xFFEEEEEE)..strokeWidth = 1;
    final axisPaint = Paint()..color = const Color(0xFFBDBDBD)..strokeWidth = 1;

    for (final v in _ySteps()) {
      final y = yOf(v);
      if (y < _tPad - 1 || y > _tPad + h + 1) continue;
      canvas.drawLine(Offset(_lPad, y), Offset(_lPad + w, y), gridPaint);
      _label(canvas, _mLabel(v), Offset(_lPad - 4, y - 5),
          align: TextAlign.right, maxW: _lPad - 6);
    }

    // Axes
    canvas.drawLine(Offset(_lPad, _tPad), Offset(_lPad, _tPad + h), axisPaint);
    canvas.drawLine(Offset(_lPad, _tPad + h), Offset(_lPad + w, _tPad + h), axisPaint);

    // Prisantydning reference line
    if (askingPrice >= minY && askingPrice <= maxY) {
      final py = yOf(askingPrice);
      _dashed(canvas, Offset(_lPad, py), Offset(_lPad + w, py),
          const Color(0xFFFF8F00), 1.5); // amber 800
      _label(canvas, _mLabel(askingPrice), Offset(_lPad - 4, py - 5),
          align: TextAlign.right, maxW: _lPad - 6,
          color: const Color(0xFFFF8F00));
      _label(canvas, 'Prisant.', Offset(_lPad + w - 2, py - 12),
          align: TextAlign.right, maxW: 48,
          color: const Color(0xFFFF8F00), fontSize: 8);
    }

    if (bids.isEmpty) return;

    // Dashed vertical lines at dropout moments
    for (final drop in drops) {
      if (drop.minute < startMinute || drop.minute > endMinute) continue;
      final x = xOf(drop.minute);
      final c = drop.participant < colors.length ? colors[drop.participant] : Colors.grey;
      _dashed(canvas, Offset(x, _tPad), Offset(x, _tPad + h),
          c.withAlpha(180), 1.5);
      _label(canvas, drop.participant == 0 ? 'Du' : 'AI ${drop.participant}',
          Offset(x, _tPad + h + 3),
          align: TextAlign.center, fontSize: 8, color: c, maxW: 40);
    }

    // Step-line showing bid progression
    final linePaint = Paint()
      ..color = const Color(0xFF455A64)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    final path = Path();
    path.moveTo(xOf(bids[0].minute), yOf(bids[0].amount));
    for (int i = 1; i < bids.length; i++) {
      final x = xOf(bids[i].minute);
      path.lineTo(x, yOf(bids[i - 1].amount)); // horizontal at old price
      path.lineTo(x, yOf(bids[i].amount));       // vertical to new price
    }
    path.lineTo(xOf(endMinute), yOf(bids.last.amount)); // extend to end
    canvas.drawPath(path, linePaint);

    // Colored dots at each bid point
    final whiteBorder = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final bid in bids) {
      final x = xOf(bid.minute);
      final y = yOf(bid.amount);
      final c = bid.bidder < colors.length ? colors[bid.bidder] : Colors.grey;
      canvas.drawCircle(Offset(x, y), 4, Paint()..color = c..style = PaintingStyle.fill);
      canvas.drawCircle(Offset(x, y), 4, whiteBorder);
    }
  }

  // Compute nice Y axis tick values.
  List<double> _ySteps() {
    final range = maxY - minY;
    final double step;
    if (range <= 500000) {
      step = 100000;
    } else if (range <= 2000000) {
      step = 250000;
    } else if (range <= 5000000) {
      step = 500000;
    } else {
      step = 1000000;
    }
    final start = (minY / step).ceil() * step;
    final result = <double>[];
    for (double v = start; v <= maxY + 1; v += step) {
      result.add(v);
    }
    return result;
  }

  String _mLabel(double v) {
    final m = v / 1000000;
    if (m >= 1) return m == m.roundToDouble() ? '${m.toInt()}M' : '${m.toStringAsFixed(1)}M';
    return '${(v / 1000).toInt()}k';
  }

  void _label(Canvas canvas, String text, Offset pos, {
    double fontSize = 9,
    Color color = Colors.grey,
    TextAlign align = TextAlign.left,
    double maxW = 60,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontSize: fontSize, color: color)),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxW);
    double dx = pos.dx;
    if (align == TextAlign.right) {
      dx = pos.dx - tp.width;
    } else if (align == TextAlign.center) {
      dx = pos.dx - tp.width / 2;
    }
    tp.paint(canvas, Offset(dx, pos.dy));
  }

  void _dashed(Canvas canvas, Offset a, Offset b, Color color, double width) {
    const dash = 4.0;
    const gap = 3.0;
    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    final len = sqrt(dx * dx + dy * dy);
    if (len == 0) return;
    final ux = dx / len;
    final uy = dy / len;
    final paint = Paint()..color = color..strokeWidth = width;
    double d = 0;
    bool draw = true;
    while (d < len) {
      final next = min(d + (draw ? dash : gap), len);
      if (draw) {
        canvas.drawLine(
          Offset(a.dx + ux * d, a.dy + uy * d),
          Offset(a.dx + ux * next, a.dy + uy * next),
          paint,
        );
      }
      d = next;
      draw = !draw;
    }
  }

  @override
  bool shouldRepaint(covariant _BidChartPainter old) =>
      bids != old.bids || drops != old.drops || askingPrice != old.askingPrice;
}
