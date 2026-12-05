<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## External hardware

List external hardware used in your project (e.g. PMOD, LED display, etc), if any

## How it works

This project implements a residual-compensated INT4 multiply-accumulate (MAC) unit using a 24-bit accumulator, an 8-bit residual path and SHIFT=2. The controller manages MAC execution, readback and clear operations.

## How to test

Run the RTL regression from the project root using cd test && make -B. The Cocotb testbench verifies reset, MAC execution, accumulator readback, residual readback and MAC clear.
