/// Intent handled by the dose detail state machine.
sealed class DoseEvent {
  const DoseEvent();
}

/// Loads or retries the stored evidence of the dose.
/// With [confirm], the dose is confirmed right after loading, as from the
/// home button; nothing happens if it is no longer pending.
final class DoseRequested extends DoseEvent {
  const DoseRequested({this.confirm = false});
  final bool confirm;
}

/// Confirms the dose by touch; ignored while busy or when not pending.
final class DoseConfirmRequested extends DoseEvent {
  const DoseConfirmRequested();
}
