//+------------------------------------------------------------------+
//|                                                      MM_Types.mqh |
//|                                        Advanced Market Making EA |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024"
#property link      ""
#property version   "1.00"
//+------------------------------------------------------------------+
//| Internal order tracking structure                                |
//+------------------------------------------------------------------+
struct MMLimitOrder
  {
   ulong            ticket;            // MT5 order ticket (0 = not placed)
   string           symbol;            // Trading symbol
   int              magic;             // Expert magic number
   double           price;             // Desired limit price
   double           volume;            // Lots
   bool             isBuy;             // true = Buy Limit, false = Sell Limit
   int              levelIndex;        // 0 = base, 1+ = grid level
   datetime         placedTime;        // When order was placed
   ENUM_ORDER_STATUS status;           // Internal tracking status
   string           comment;           // Order comment
  };
//+------------------------------------------------------------------+
//| Per-symbol configuration                                         |
//+------------------------------------------------------------------+
struct MMSymbolConfig
  {
   string           symbol;            // Symbol name
   double           baseVolume;        // Base order volume in lots
   double           quoteSpreadMultiplier; // Spread multiplier for quoting
   double           minQuoteDist;      // Minimum distance from fair price (points)
   double           maxQuoteDist;      // Maximum distance from fair price (points)
   int              maxSpread;         // Max spread in points (0=disabled)
   double           maxPosition;       // Maximum net position per symbol (lots)
   double           inventoryTarget;   // Target net position (lots)
   double           inventorySkewFactor; // Skew aggressiveness [0.0-1.0]
   int              gridLevels;        // Number of grid levels
   double           gridSpacing;       // Grid level spacing (points)
   double           gridVolumeMultiplier; // Volume multiplier per grid level
   int              atrPeriod;         // ATR calculation period
   ENUM_VOL_METHOD  volMethod;         // Volatility method override (VOL_METHOD_ATR or VOL_METHOD_STDDEV)
   int              stdDevPeriod;      // StdDev calculation period (0=use global)
   int              stopLoss;          // Stop loss in points (0=off)
   int              takeProfit;        // Take profit in points (0=off)
  };
//+------------------------------------------------------------------+
//| Engine runtime state                                             |
//+------------------------------------------------------------------+
struct MMEngineState
  {
   double           currentDrawdownPct;  // Current drawdown percentage
   double           dailyLossPct;        // Current daily loss percentage
   int              totalOpenOrders;     // Total pending orders across symbols
   double           totalExposure;       // Total position exposure (lots)
   bool             riskHalt;            // True = risk limits breached
   bool             initialized;         // True = engine initialized
  };
//+------------------------------------------------------------------+
