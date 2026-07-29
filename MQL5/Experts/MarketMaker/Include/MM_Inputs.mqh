//+------------------------------------------------------------------+
//|                                                      MM_Inputs.mqh |
//|                                        Advanced Market Making EA |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024"
#property link      ""
#property version   "1.00"
//+------------------------------------------------------------------+
//| INPUT PARAMETERS                                                 |
//+------------------------------------------------------------------+

//--- General Settings
input group "=== General Settings ==="
input string    Inp_Symbols               = "XAUUSDe";                 // Symbols to trade (comma-sep)
input int       Inp_MagicNumber           = 202401;                   // Magic number
input ENUM_TIMEFRAMES Inp_Timeframe       = PERIOD_CURRENT;           // Chart timeframe
input int       Inp_MaxSpread             = 100000;                   // Max spread (points, high=disabled for B-Book+PT)
input bool      Inp_TradeOnTimer          = false;                    // Use OnTimer instead of OnTick
input int       Inp_TimerInterval         = 1000;                     // Timer interval (ms)

//--- Market Making Settings
input group "=== Market Making Settings ==="
input double    Inp_QuoteSpreadMultiplier = 2.0;                      // Base quote spread multiplier
input double    Inp_MinQuoteDistance      = 30.0;                     // Min distance from price (points) - XAUUSD probed
input double    Inp_MaxQuoteDistance      = 500.0;                    // Max distance from price (points)
input double    Inp_BaseVolume            = 0.01;                     // Base order volume (lots)
input int       Inp_QuoteRefreshSec       = 5;                        // Quote refresh interval (sec)
input ENUM_FAIR_PRICE Inp_FairPriceType   = FAIR_PRICE_MID;           // Fair price calculation

//--- Grid Settings
input group "=== Grid Settings ==="
input bool      Inp_GridEnabled           = false;                    // Enable grid overlay
input int       Inp_GridLevels            = 3;                        // Number of grid levels per side
input double    Inp_GridSpacing           = 50.0;                     // Grid spacing (points)
input double    Inp_GridVolumeMultiplier  = 1.5;                      // Volume multiplier per level
input double    Inp_GridTakeProfit        = 0.0;                      // Grid TP for entire position (pts)

//--- Inventory Management
input group "=== Inventory Management ==="
input double    Inp_MaxPosition           = 1.0;                      // Max position per symbol (lots)
input double    Inp_InventoryTarget       = 0.0;                      // Target net position (lots)
input double    Inp_InventorySkewFactor   = 0.5;                      // Inventory skew aggressiveness
input bool      Inp_HedgeEnabled          = false;                    // Enable hedge market orders
input double    Inp_HedgeThreshold        = 0.7;                      // Skew threshold for hedge fire

//--- Risk Controls
input group "=== Risk Controls ==="
input double    Inp_MaxDrawdown           = 5.0;                      // Max drawdown (%)
input double    Inp_MaxDailyLoss          = 5.0;                      // Max daily loss (%)
input int       Inp_MaxOrdersPerSymbol    = 10;                       // Max pending orders per symbol
input double    Inp_MaxTotalExposure      = 5.0;                      // Max total exposure (lots)
input bool      Inp_RiskHaltOnBreach      = true;                     // Stop trading on limit breach
input bool      Inp_CloseOnBreach         = false;                    // Flatten positions on breach

//--- Volatility Adjustment
input group "=== Volatility Adjustment ==="
input bool      Inp_VolatilityAdjust      = true;                     // Enable volatility-based quoting
input ENUM_VOL_METHOD Inp_VolMethod       = VOL_METHOD_STDDEV;        // Volatility method (ATR or StdDev)
input int       Inp_ATRPeriod             = 14;                       // ATR calculation period (bars)
input ENUM_TIMEFRAMES Inp_ATRTimeframe    = PERIOD_M15;               // ATR timeframe
input int       Inp_StdDevPeriod          = 24;                       // StdDev calculation period (bars)
input ENUM_TIMEFRAMES Inp_StdDevTimeframe = PERIOD_H1;                // StdDev bar timeframe

//--- Order Settings
input group "=== Order Settings ==="
input int       Inp_OrderExpiry           = 0;                        // Order expiry (sec, 0=GTC)
input int       Inp_Slippage              = 10;                       // Slippage (points)
input int       Inp_Deviation             = 10;                       // Deviation (points)
input ENUM_ORDER_TYPE_FILLING Inp_Filling = ORDER_FILLING_RETURN;     // Order filling mode (RETURN for limit orders)
input int       Inp_StopLoss              = 500;                      // Stop loss (points, 0=off)
input int       Inp_TakeProfit            = 0;                        // Take profit (points, 0=off)

//--- Execution Mode
input group "=== Execution Mode ==="
input ENUM_EXECUTION_MODE Inp_ExecutionMode = EXECUTION_MODE_LIMIT_ORDER; // v1=Limit orders, v2=Price trigger

//--- Quoting Mode
input group "=== Quoting Mode ==="
input ENUM_QUOTE_MODE Inp_QuoteMode       = QUOTE_MODE_BBOOK;           // Quoting mode (A-Book/B-Book)

//--- Logging
//--- Quote Lifetime
input group "=== Quote Lifetime ==="
input int       Inp_QuoteMaxAgeSec        = 1800;                     // Max order age before cancel (sec, 0=off)

//--- Logging
input ENUM_LOG_LEVEL Inp_LogLevel         = LOG_LEVEL_TRACE;           // Logging verbosity (TRACE for diagnostics)
input ENUM_LOG_OUTPUT Inp_LogOutput       = LOG_OUTPUT_BOTH;           // Log output: 0=Print, 1=File, 2=Both

//--- Quote Imbalance Detection
input group "=== Quote Imbalance Detection ==="
input bool      Inp_QuoteImbalanceEnabled = false;                    // Enable Bid/Ask imbalance detection
input int       Inp_ImbalanceWindowTicks  = 50;                       // Tick window for imbalance calculation
input double    Inp_ImbalanceThreshold    = 0.6;                      // Imbalance threshold [0.0-1.0]
//+------------------------------------------------------------------+
