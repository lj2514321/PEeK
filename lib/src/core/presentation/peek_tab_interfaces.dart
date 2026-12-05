/// Contract implemented by top-level navigation pages that can scroll back
/// to the top when the user re-selects the active tab.
abstract interface class PeekScrollableTab {
  void scrollToTop();
}

/// Contract implemented by top-level navigation pages that can recover
/// failed initial loads when server connectivity returns.
abstract interface class PeekRefreshableTab {
  void refreshOnReconnect();
}

/// Contract implemented by the shell search bar state so the app shell can
/// programmatically focus or unfocus it without depending on feature classes.
abstract interface class PeekSearchBarHost {
  void focus();

  void unfocus();
}
