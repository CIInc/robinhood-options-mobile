import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:robinhood_options_mobile/model/portfolio.dart';
import 'package:robinhood_options_mobile/services/home_widget_service.dart';

class PortfolioStore extends ChangeNotifier {
  final bool _persistToHomeWidget;

  /// Internal, private state of the store.
  final List<Portfolio> _items = [];
  bool _isLoading = false;

  PortfolioStore({bool persistToHomeWidget = true})
      : _persistToHomeWidget = persistToHomeWidget;

  /// An unmodifiable view of the items in the store.
  UnmodifiableListView<Portfolio> get items => UnmodifiableListView(_items);

  bool get isLoading => _isLoading;

  void setLoading(bool loading) {
    if (_isLoading != loading) {
      _isLoading = loading;
      // Defer notification to avoid errors during build phase
      Future.microtask(() => notifyListeners());
    }
  }

  /// The current total price of all items (assuming all items cost $42).
  //int get totalPrice => _items.length * 42;

  void add(Portfolio item) {
    _items.add(item);
    if (_persistToHomeWidget) {
      HomeWidgetService.updatePortfolio(item);
    }
    // This call tells the widgets that are listening to this model to rebuild.
    notifyListeners();
  }

  void removeAll() {
    _items.clear();
    // This call tells the widgets that are listening to this model to rebuild.
    notifyListeners();
  }

  bool update(Portfolio item) {
    var index = _items.indexWhere((element) =>
        (item.url.isNotEmpty && element.url == item.url) ||
        (item.account.isNotEmpty && element.account == item.account));
    if (index == -1) {
      return false;
    }
    _items[index] = item;
    if (_persistToHomeWidget) {
      HomeWidgetService.updatePortfolio(item);
    }
    notifyListeners();
    return true;
  }

  void addOrUpdate(Portfolio item) {
    if (!update(item)) {
      add(item);
    }
  }

  void remove(Portfolio item) {
    var index = _items.indexWhere((element) =>
        (item.url.isNotEmpty && element.url == item.url) ||
        (item.account.isNotEmpty && element.account == item.account));
    if (index != -1) {
      _items.removeAt(index);
      notifyListeners();
    }
  }
}
