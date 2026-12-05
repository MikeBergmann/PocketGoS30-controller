#!/bin/sh
# Runs ON the S30 (pushed by scripts/uart_probe.cmd). Sends a continuous 0x55 pattern on UART1 (PG6 = TX).
# 0x55 in 8N1 is a perfect alternating 0/1 square wave, easy to find on a scope. Default 120 s.
end=$(( $(date +%s) + ${1:-120} ))
while [ $(date +%s) -lt $end ]; do
  echo UUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUU > /dev/ttyS1
done
echo probe finished
