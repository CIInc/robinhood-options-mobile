# Intraday 0DTE Volatility, Net Dealer GEX & Pin Magnetism Radar

**Feature Status:** Implemented (`v0.69.0`, [Issue #304](https://github.com/CIInc/robinhood-options-mobile/issues/304))

## Overview

The **Intraday 0DTE GEX & Pin Radar** (`ZeroDteGexRadarWidget`) isolates `0DTE` and `1DTE` options contracts to surface real-time dealer gamma positioning, the **Zero Gamma Flip** inflection level, the **4:00 PM Pin Magnet Strike**, and **1h / 3h Intraday Charm Decay** & market-maker re-hedging pressure.

## Key Capabilities

1. **Dedicated `0dte` / `1dte` Expiration Filtering (`gamma-exposure.ts`):**
   - Filters option chains to same-day (`0dte`) or next-day (`1dte`) expirations with a short 5-minute intraday cache TTL (`INTRADAY_GEX_CACHE_TTL`) vs. the 4-hour aggregate cache.
   - `GammaExposureWidget` also exposes `0DTE (Today)` and `1DTE (Tomorrow)` filters directly in its expiration dropdown.
2. **4:00 PM Pin Magnet & Zero Gamma Flip:**
   - `computePinMagnetAndCharm` identifies `pinMagnetStrike` and `pinMagnetStrength` (0–100 concentration score weighted by positive net GEX and open interest).
   - `ZeroDteGexRadarWidget` highlights Spot Price, Zero Gamma Flip (`Above Flip` / `Below Flip`), and 4:00 PM Pin Magnet side-by-side.
3. **Intraday Charm Decay & Re-Hedge Flow:**
   - Computes 1-hour and 3-hour Black-Scholes Charm (`-∂Δ/∂t`) decay (`charmDecay1h`, `charmDecay3h`) and `estimatedRehedgeShares` to quantify expected market-maker share buying or selling pressure into the close.
4. **Live Stream Throttling & Staleness Safeguards:**
   - Subscribes to live spot updates with `250ms` stream throttling (`_streamThrottle`) and displays an explicit `Fresh` / `Stale` timestamp pill (`isIntradayStale`).

## Visual Walkthrough

![0DTE GEX Radar Overview](images/zero-dte-gex-radar/zero-dte-gex-radar.png)

*`ZeroDteGexRadarWidget` inside `GammaExposureDashboardWidget` showing `0DTE`/`1DTE`/`All` filters, freshness status, Zero Gamma Flip, 4:00 PM Pin Magnet, and Intraday Charm Decay.*

![Strike-by-Strike Net GEX Bars](images/zero-dte-gex-radar/zero-dte-strike-bars.png)

*Interactive strike-by-strike Net GEX bar profile highlighting long-gamma vs. short-gamma strikes and the `PIN` magnet badge.*
