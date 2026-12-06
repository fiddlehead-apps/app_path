# Replay fixtures

Synthetic traces only (invented coordinates). Real traces from the recorder test go to `Fixtures/Private/`, which git ignores.

- `<name>.trace.json`: a `RawTrace` as the Diagnostics raw-trace export writes it: `points`, `visits`, `motion`, `steps`, `status`, ISO 8601 times.
- `<name>.expected.json`: the timeline it should produce: `visits` and `legs` (`start`, `end`, `mode`), and a `baseline` with the minimum `visitRecall` and `modeAccuracy` (0–1).

Run all of them:

```bash
swift run --package-path SolaPathKit path-replay --all Fixtures/Replay
```

The command exits with 1 when a measure falls below its baseline.
