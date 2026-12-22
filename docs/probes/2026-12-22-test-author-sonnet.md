# Probe: the step-test-author on Sonnet against Opus

- Date: 2026-12-22
- Plugin: 0.7.0, run by the owner in the repository of the project the runs come from
- For: `docs/studies/2026-12-22-tests-passing-before-the-code.md`, the model of `agents/step-test-author.md`

The test-author on Opus and on Sonnet, one run each, on four past chunks, from each chunk's base commit, scored on 12 mutants per chunk written before either run.

Results: Sonnet's tests killed the same mutants and covered the same spec cases as Opus's, for a third of the cost ($0.96 against $2.95). 2 of its 4 runs broke a rule, none of Opus's 4: an invalid red, and a read of the source the chunk changes, which the probe's missing stub step pushed toward. Every test-author run was at effort `high`; the mutants' agents at `medium`.

The tables, the method and what follows from them: `docs/studies/2026-12-22-tests-passing-before-the-code.md`, *The probe of a cheaper model*.
