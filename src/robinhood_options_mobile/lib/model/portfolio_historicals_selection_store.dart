import 'package:flutter/foundation.dart';
import 'package:robinhood_options_mobile/model/equity_historical.dart';

class PortfolioHistoricalsSelectionStore extends ChangeNotifier {
  EquityHistorical? selection;
  EquityHistorical? rangeStart;
  EquityHistorical? rangeEnd;
  bool rangeSelectionMode = false;

  bool get isRangeActive =>
      rangeStart?.beginsAt != null && rangeEnd?.beginsAt != null;

  EquityHistorical? get normalizedRangeStart {
    if (!isRangeActive) return rangeStart;
    return rangeStart!.beginsAt!.isAfter(rangeEnd!.beginsAt!)
        ? rangeEnd
        : rangeStart;
  }

  EquityHistorical? get normalizedRangeEnd {
    if (!isRangeActive) return rangeEnd;
    return rangeStart!.beginsAt!.isAfter(rangeEnd!.beginsAt!)
        ? rangeStart
        : rangeEnd;
  }

  void selectionChanged(EquityHistorical? historical) {
    if (selection != historical) {
      selection = historical;
      notifyListeners();
    }
  }

  void setRangeSelectionMode(bool enabled) {
    if (rangeSelectionMode == enabled) return;
    rangeSelectionMode = enabled;
    if (!enabled) {
      rangeStart = null;
      rangeEnd = null;
    }
    notifyListeners();
  }

  /// Begins a horizontal drag-range selection at [start].
  void beginDragRange(EquityHistorical? start) {
    if (start == null || start.beginsAt == null) return;
    rangeStart = start;
    rangeEnd = start;
    selection = start;
    notifyListeners();
  }

  /// Updates the trailing endpoint of an active horizontal drag-range selection.
  void updateDragRange(EquityHistorical? end) {
    if (end == null || end.beginsAt == null) return;
    if (rangeStart == null) {
      beginDragRange(end);
      return;
    }
    if (rangeEnd?.beginsAt == end.beginsAt) return;
    rangeEnd = end;
    selection = normalizedRangeEnd;
    notifyListeners();
  }

  /// Records a tap/selection point while in range selection mode.
  /// First pick sets [rangeStart]; second pick sets [rangeEnd] and keeps both
  /// highlighted; a third pick restarts the range at the new point.
  void selectRangePoint(EquityHistorical? historical) {
    if (historical == null || historical.beginsAt == null) return;
    if (rangeStart == null || rangeEnd != null) {
      rangeStart = historical;
      rangeEnd = null;
      selection = historical;
    } else if (rangeStart!.beginsAt == historical.beginsAt) {
      // Ignore duplicate tap on the same bar
      return;
    } else {
      rangeEnd = historical;
      selection = normalizedRangeEnd;
    }
    notifyListeners();
  }

  void setRange(EquityHistorical start, EquityHistorical end) {
    rangeStart = start;
    rangeEnd = end;
    selection = normalizedRangeEnd;
    notifyListeners();
  }

  void clearRange({bool exitMode = false}) {
    final hadState = rangeStart != null ||
        rangeEnd != null ||
        (exitMode && rangeSelectionMode);
    rangeStart = null;
    rangeEnd = null;
    if (exitMode) {
      rangeSelectionMode = false;
    }
    if (hadState) {
      notifyListeners();
    }
  }

  void notify() {
    notifyListeners();
  }
}
