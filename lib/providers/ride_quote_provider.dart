import 'package:flutter/material.dart';
import '../models/trip_quote.dart';

class RideQuoteProvider extends ChangeNotifier {
  TripQuote? _quote;

  TripQuote? get quote => _quote;
  bool get hasQuote => _quote != null;

  void setQuote(TripQuote quote) {
    _quote = quote;
    notifyListeners();
  }

  void clearQuote() {
    _quote = null;
    notifyListeners();
  }
}
