import 'resort_index.dart';

class TelemetryResortSelection {
  Resort? _active;
  String? _lastGpsResortId;
  bool _hasGpsObservation = false;
  bool _manuallySelected = false;
  bool _awaitingGpsBaseline = false;
  String? _manualGpsBaselineId;
  int _focusRevision = 0;

  Resort? get active => _active;
  bool get manuallySelected => _manuallySelected;
  int get focusRevision => _focusRevision;

  void select(Resort resort) {
    _active = resort;
    _manuallySelected = true;
    _awaitingGpsBaseline = !_hasGpsObservation;
    _manualGpsBaselineId = _lastGpsResortId;
    _focusRevision++;
  }

  void observeGps(Resort? resort) {
    _hasGpsObservation = true;
    _lastGpsResortId = resort?.id;
    if (_manuallySelected) {
      if (_awaitingGpsBaseline) {
        _awaitingGpsBaseline = false;
        _manualGpsBaselineId = resort?.id;
        return;
      }
      if (resort == null || resort.id == _manualGpsBaselineId) return;
    }
    _active = resort;
    _manuallySelected = false;
  }

  void followGps(Resort resort) {
    _hasGpsObservation = true;
    _lastGpsResortId = resort.id;
    _active = resort;
    _manuallySelected = false;
  }
}
