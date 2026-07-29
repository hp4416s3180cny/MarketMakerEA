//+------------------------------------------------------------------+
//|                                                      MM_Config.mqh |
//|                                        Advanced Market Making EA |
//+------------------------------------------------------------------+
//| Purpose: Runtime-overridable global config variables             |
//|          Initialized from Inp_* defaults, then may be overridden |
//|          by trd.json in OnInit(). All code references g_*         |
//|          (not Inp_*) to allow runtime configuration overrides.    |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024"
#property link      ""
#property version   "1.00"
//+------------------------------------------------------------------+
//| Runtime configuration globals (initialized from Inp_ defaults)   |
//+------------------------------------------------------------------+

//--- General Settings
string            g_Symbols              = Inp_Symbols;
int               g_MagicNumber          = Inp_MagicNumber;
ENUM_TIMEFRAMES   g_Timeframe            = Inp_Timeframe;
int               g_MaxSpread            = Inp_MaxSpread;
bool              g_TradeOnTimer         = Inp_TradeOnTimer;
int               g_TimerInterval        = Inp_TimerInterval;

//--- Market Making Settings
double            g_QuoteSpreadMultiplier = Inp_QuoteSpreadMultiplier;
double            g_MinQuoteDistance      = Inp_MinQuoteDistance;
double            g_MaxQuoteDistance      = Inp_MaxQuoteDistance;
double            g_BaseVolume            = Inp_BaseVolume;
int               g_QuoteRefreshSec       = Inp_QuoteRefreshSec;
int               g_QuoteMaxAgeSec        = Inp_QuoteMaxAgeSec;
ENUM_FAIR_PRICE   g_FairPriceType         = Inp_FairPriceType;

//--- Grid Settings
bool              g_GridEnabled           = Inp_GridEnabled;
int               g_GridLevels            = Inp_GridLevels;
double            g_GridSpacing           = Inp_GridSpacing;
double            g_GridVolumeMultiplier  = Inp_GridVolumeMultiplier;
double            g_GridTakeProfit        = Inp_GridTakeProfit;

//--- Inventory Management
double            g_MaxPosition           = Inp_MaxPosition;
double            g_InventoryTarget       = Inp_InventoryTarget;
double            g_InventorySkewFactor   = Inp_InventorySkewFactor;
bool              g_HedgeEnabled          = Inp_HedgeEnabled;
double            g_HedgeThreshold        = Inp_HedgeThreshold;

//--- Risk Controls
double            g_MaxDrawdown           = Inp_MaxDrawdown;
double            g_MaxDailyLoss          = Inp_MaxDailyLoss;
int               g_MaxOrdersPerSymbol    = Inp_MaxOrdersPerSymbol;
double            g_MaxTotalExposure      = Inp_MaxTotalExposure;
bool              g_RiskHaltOnBreach      = Inp_RiskHaltOnBreach;
bool              g_CloseOnBreach         = Inp_CloseOnBreach;

//--- Volatility Adjustment
bool              g_VolatilityAdjust      = Inp_VolatilityAdjust;
ENUM_VOL_METHOD   g_VolMethod             = Inp_VolMethod;
int               g_ATRPeriod             = Inp_ATRPeriod;
ENUM_TIMEFRAMES   g_ATRTimeframe          = Inp_ATRTimeframe;
int               g_StdDevPeriod          = Inp_StdDevPeriod;
ENUM_TIMEFRAMES   g_StdDevTimeframe       = Inp_StdDevTimeframe;

//--- Order Settings
int               g_OrderExpiry           = Inp_OrderExpiry;
int               g_Slippage              = Inp_Slippage;
int               g_Deviation             = Inp_Deviation;
ENUM_ORDER_TYPE_FILLING g_Filling         = Inp_Filling;
int               g_StopLoss              = Inp_StopLoss;
int               g_TakeProfit            = Inp_TakeProfit;

//--- Execution Mode
ENUM_EXECUTION_MODE g_ExecutionMode       = Inp_ExecutionMode;

//--- Quoting Mode
ENUM_QUOTE_MODE   g_QuoteMode             = Inp_QuoteMode;

//--- Logging
ENUM_LOG_LEVEL    g_LogLevel              = Inp_LogLevel;
ENUM_LOG_OUTPUT   g_LogOutput             = Inp_LogOutput;

//--- Quote Imbalance Detection
bool              g_QuoteImbalanceEnabled = Inp_QuoteImbalanceEnabled;
int               g_ImbalanceWindowTicks  = Inp_ImbalanceWindowTicks;
double            g_ImbalanceThreshold    = Inp_ImbalanceThreshold;

//--- Per-symbol configs (loaded from trd.json per_symbol section)
MMSymbolConfig   g_PerSymbolConfigs[];    // Per-symbol overrides
int              g_PerSymbolCount=0;       // Number of per-symbol configs loaded
//+------------------------------------------------------------------+
