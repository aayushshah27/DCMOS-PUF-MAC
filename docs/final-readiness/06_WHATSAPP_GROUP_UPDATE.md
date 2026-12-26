# WhatsApp group update draft

Hey everyone! I've completed my final pre-hardware documentation and readiness work for the frozen Jan32 32-MAC implementation.

I reviewed the Jan32 release package and prepared the following additions under `docs/final-readiness/`:

1. A 5 January board bring-up and verification protocol, including pass/stop criteria and failure handling.
2. The MAC architecture and FPGA implementation paper section, with simulation, implementation and physical-measurement claims clearly separated.
3. A CSV and analysis handoff for Het, including the board/lane/phase/repeat hierarchy and the required ingestion checks.
4. An evidence register and physical board run-log template.

A clarification from the frozen schedule: the 71 positions are 70 distinct nominal phase settings (`0, -2, ... -138`) plus one return-to-zero control. The full movement is 69 decrement commands and 69 increment commands, 138 phase commands total. Adjacent recorded settings are two nominal MMCM steps apart (about 35.714 ps), while the nominal single-step resolution is 17.857 ps.

The Jan32 software-stub datasets remain clearly labelled as simulated. Their 227,200 rows validate acquisition and CSV handling only; they are not physical PUF measurements. The +0.025 ns hold margin and the initial-180-degree-only static timing scope are included as hardware bring-up watch items.

I have not changed the frozen RTL, bitstream, HWH, acquisition script or release manifest. The next evidence milestone is physical board bring-up and validated hardware data. Please review the new documentation and flag any correction before we use it during the board session.
