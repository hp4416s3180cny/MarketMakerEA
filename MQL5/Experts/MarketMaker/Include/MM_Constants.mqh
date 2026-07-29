//+------------------------------------------------------------------+
//|                                                  MM_Constants.mqh |
//|                                        Advanced Market Making EA |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024"
#property link      ""
#property version   "1.00"
//+------------------------------------------------------------------+
//| Fair price calculation method                                    |
//+------------------------------------------------------------------+
enum ENUM_FAIR_PRICE
  {
   FAIR_PRICE_MID      =0,   // Mid price (bid+ask)/2
   FAIR_PRICE_WEIGHTED =1,   // Weighted mid
   FAIR_PRICE_LAST     =2,   // Last trade price
   FAIR_PRICE_VWAP     =3    // Volume-weighted average
  };
//+------------------------------------------------------------------+
//| Logging verbosity level                                          |
//+------------------------------------------------------------------+
enum ENUM_LOG_LEVEL
  {
   LOG_LEVEL_SILENT  =0,
   LOG_LEVEL_NORMAL  =1,
   LOG_LEVEL_VERBOSE =2,
   LOG_LEVEL_TRACE   =3
  };
//+------------------------------------------------------------------+
//| Internal order tracking status                                   |
//+------------------------------------------------------------------+
enum ENUM_ORDER_STATUS
  {
   ORDER_STS_PENDING    =0,   // Order placed, waiting
   ORDER_STS_FILLED     =1,   // Order fully executed
   ORDER_STS_CANCELLED  =2,   // Order manually cancelled
   ORDER_STS_EXPIRED    =3,   // Order expired
   ORDER_STS_REJECTED   =4,   // Order rejected by broker
   ORDER_STS_PARTIAL    =5    // Order partially filled
  };
//+------------------------------------------------------------------+
//| Log output destination                                           |
//+------------------------------------------------------------------+
enum ENUM_LOG_OUTPUT
  {
   LOG_OUTPUT_PRINT =0,   // Print to Experts tab only
   LOG_OUTPUT_FILE  =1,   // Write to log file only
   LOG_OUTPUT_BOTH  =2    // Both Print and file
  };
//+------------------------------------------------------------------+
//| Volatility calculation method                                    |
//+------------------------------------------------------------------+
enum ENUM_VOL_METHOD
  {
   VOL_METHOD_ATR    =0,   // Average True Range
   VOL_METHOD_STDDEV =1    // Price displacement standard deviation
  };
//+------------------------------------------------------------------+
//| Quoting mode (A-Book / B-Book)                                  |
//+------------------------------------------------------------------+
enum ENUM_QUOTE_MODE
  {
   QUOTE_MODE_ABOOK  =0,   // A-Book: allow quotes inside market spread (ECN/STP)
   QUOTE_MODE_BBOOK  =1    // B-Book: force quotes outside market spread (market maker)
  };
//+------------------------------------------------------------------+
//| Execution mode (v1 = limit orders + CloseBy, v2 = price trigger) |
//+------------------------------------------------------------------+
enum ENUM_EXECUTION_MODE
  {
   EXECUTION_MODE_LIMIT_ORDER   = 0,   // v1: Place limit orders + CloseBy
   EXECUTION_MODE_PRICE_TRIGGER = 1    // v2: Price-triggered market execution
  };
//+------------------------------------------------------------------+
//| Constants                                                        |
//+------------------------------------------------------------------+
#define MM_PREFIX              "MM_"      // Order comment prefix
#define MM_MAX_SYMBOLS         10         // Maximum symbols to trade
#define MM_MAX_GRID_LEVELS     10         // Maximum grid levels per side
#define MM_INVALID_TICKET      0          // Invalid order ticket
#define MM_MAGIC_BASE          202401     // Base magic number
#define MM_MAX_REFRESH_RATE_MS 200        // Minimum time between refreshes (ms)
#define MM_ATR_HANDLE_MAX      100        // Maximum ATR handle retries
#define MM_IMBALANCE_MIN_TICKS 10         // Minimum ticks for imbalance calculation
//+------------------------------------------------------------------+
