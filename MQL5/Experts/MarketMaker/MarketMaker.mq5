//+------------------------------------------------------------------+
//|                                                      MarketMaker.mq5 |
//|                                        Advanced Market Making EA |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024"
#property link      ""
#property version   "2.00"
#property description "Advanced Market Making Expert Advisor"
#property description "Price-triggered market execution with dynamic"
#property description "spread-based quoting, grid overlay, and"
#property description "inventory management."
//+------------------------------------------------------------------+
//| Include master header                                            |
//+------------------------------------------------------------------+
#include "MarketMaker.mqh"
//+------------------------------------------------------------------+
//| Global variables                                                 |
//+------------------------------------------------------------------+
MM_Logger *g_logger = NULL;
MM_Engine *g_engine  = NULL;
bool       g_initialized = false;
//+------------------------------------------------------------------+
//| Enum string conversion helpers (MQL5 lacks StringToEnum)         |
//+------------------------------------------------------------------+
ENUM_TIMEFRAMES StrToTimeframe(const string s)
  {
   if(s=="PERIOD_M1") return(PERIOD_M1);
   if(s=="PERIOD_M5") return(PERIOD_M5);
   if(s=="PERIOD_M15") return(PERIOD_M15);
   if(s=="PERIOD_M30") return(PERIOD_M30);
   if(s=="PERIOD_H1") return(PERIOD_H1);
   if(s=="PERIOD_H4") return(PERIOD_H4);
   if(s=="PERIOD_D1") return(PERIOD_D1);
   if(s=="PERIOD_W1") return(PERIOD_W1);
   if(s=="PERIOD_MN1") return(PERIOD_MN1);
   return(PERIOD_CURRENT);
  }
ENUM_FAIR_PRICE StrToFairPrice(const string s)
  {
   if(s=="FAIR_PRICE_WEIGHTED") return(FAIR_PRICE_WEIGHTED);
   if(s=="FAIR_PRICE_LAST") return(FAIR_PRICE_LAST);
   if(s=="FAIR_PRICE_VWAP") return(FAIR_PRICE_VWAP);
   return(FAIR_PRICE_MID);
  }
ENUM_ORDER_TYPE_FILLING StrToFilling(const string s)
  {
   if(s=="ORDER_FILLING_IOC") return(ORDER_FILLING_IOC);
   if(s=="ORDER_FILLING_RETURN") return(ORDER_FILLING_RETURN);
   return(ORDER_FILLING_FOK);
  }
ENUM_LOG_LEVEL StrToLogLevel(const string s)
  {
   if(s=="LOG_LEVEL_SILENT" || s=="0") return(LOG_LEVEL_SILENT);
   if(s=="LOG_LEVEL_NORMAL" || s=="1") return(LOG_LEVEL_NORMAL);
   if(s=="LOG_LEVEL_TRACE" || s=="3") return(LOG_LEVEL_TRACE);
   return(LOG_LEVEL_VERBOSE);
  }
ENUM_EXECUTION_MODE StrToExecutionMode(const string s)
  {
   if(s=="PRICE_TRIGGER" || s=="1") return(EXECUTION_MODE_PRICE_TRIGGER);
   return(EXECUTION_MODE_LIMIT_ORDER);
  }
ENUM_LOG_OUTPUT StrToLogOutput(const string s)
  {
   if(s=="LOG_OUTPUT_FILE" || s=="1") return(LOG_OUTPUT_FILE);
   if(s=="LOG_OUTPUT_BOTH" || s=="2") return(LOG_OUTPUT_BOTH);
   return(LOG_OUTPUT_PRINT);
  }
ENUM_VOL_METHOD StrToVolMethod(const string s)
  {
   if(s=="STDDEV") return(VOL_METHOD_STDDEV);
   return(VOL_METHOD_ATR);
  }
//+------------------------------------------------------------------+
//| Load configuration from trd.json into runtime g_* globals        |
//+------------------------------------------------------------------+
void LoadConfigOverrides(void)
  {
   MM_ConfigManager config;
   ENUM_CFG_PARSE_RESULT cfgResult=config.Load("trd.json");

   if(cfgResult==CFG_FILE_NOT_FOUND)
     {
      Print("[MM][WARN] trd.json not found. Using all compiled default parameter values.");
      return;
     }
   else if(cfgResult==CFG_PARSE_ERROR)
     {
      Print("[MM][WARN] trd.json parse error: "+config.LastError()+". Using defaults.");
      return;
     }

   Print("[MM][INFO] trd.json loaded successfully. Applying overrides...");

//=== Helper: override g_* variable if key exists in trd.json ===
#define CFG_OVERRIDE_STR(gvar,key) \
   if(config.HasKey(key)) { \
      gvar=config.GetString(key,gvar); \
      Print("[MM][CFG] "+key+" = \""+gvar+"\""); } \
   else { Print("[MM][WARN] trd.json missing '"+key+"'. Keeping compiled default."); }

#define CFG_OVERRIDE_DBL(gvar,key) \
   if(config.HasKey(key)) { \
      double _old=gvar; \
      gvar=config.GetDouble(key,gvar); \
      Print("[MM][CFG] "+key+" = "+DoubleToString(gvar,2)+" (was "+DoubleToString(_old,2)+")"); } \
   else { Print("[MM][WARN] trd.json missing '"+key+"'. Keeping compiled default."); }

#define CFG_OVERRIDE_INT(gvar,key) \
   if(config.HasKey(key)) { \
      int _old=gvar; \
      gvar=config.GetInt(key,gvar); \
      Print("[MM][CFG] "+key+" = "+(string)gvar+" (was "+(string)_old+")"); } \
   else { Print("[MM][WARN] trd.json missing '"+key+"'. Keeping compiled default."); }

#define CFG_OVERRIDE_BOOL(gvar,key) \
   if(config.HasKey(key)) { \
      bool _old=gvar; \
      gvar=config.GetBool(key,gvar); \
      Print("[MM][CFG] "+key+" = "+(gvar?"true":"false")+" (was "+(_old?"true":"false")+")"); } \
   else { Print("[MM][WARN] trd.json missing '"+key+"'. Keeping compiled default."); }

//=== General Settings ===
   CFG_OVERRIDE_STR(g_Symbols,"general.symbols")
   CFG_OVERRIDE_INT(g_MagicNumber,"general.magic_number")
   CFG_OVERRIDE_INT(g_MaxSpread,"general.max_spread")
   CFG_OVERRIDE_BOOL(g_TradeOnTimer,"general.trade_on_timer")
   CFG_OVERRIDE_INT(g_TimerInterval,"general.timer_interval")

   if(config.HasKey("general.timeframe"))
     {
      string tfStr=config.GetString("general.timeframe","PERIOD_CURRENT");
      g_Timeframe=StrToTimeframe(tfStr);
      Print("[MM][CFG] general.timeframe = "+tfStr);
     }
   else
      Print("[MM][WARN] trd.json missing 'general.timeframe'. Keeping compiled default.");

//=== Market Making Settings ===
   CFG_OVERRIDE_DBL(g_QuoteSpreadMultiplier,"market_making.quote_spread_multiplier")
   CFG_OVERRIDE_DBL(g_MinQuoteDistance,"market_making.min_quote_distance")
   CFG_OVERRIDE_DBL(g_MaxQuoteDistance,"market_making.max_quote_distance")
   CFG_OVERRIDE_DBL(g_BaseVolume,"market_making.base_volume")
   CFG_OVERRIDE_INT(g_QuoteRefreshSec,"market_making.quote_refresh_sec")
   CFG_OVERRIDE_INT(g_QuoteMaxAgeSec,"market_making.quote_max_age_sec")

   if(config.HasKey("market_making.fair_price_type"))
     {
      string fpStr=config.GetString("market_making.fair_price_type","FAIR_PRICE_MID");
      g_FairPriceType=StrToFairPrice(fpStr);
      Print("[MM][CFG] market_making.fair_price_type = "+fpStr);
     }
   else
      Print("[MM][WARN] trd.json missing 'market_making.fair_price_type'. Keeping compiled default.");

//=== Grid Settings ===
   CFG_OVERRIDE_BOOL(g_GridEnabled,"grid.enabled")
   CFG_OVERRIDE_INT(g_GridLevels,"grid.levels")
   CFG_OVERRIDE_DBL(g_GridSpacing,"grid.spacing")
   CFG_OVERRIDE_DBL(g_GridVolumeMultiplier,"grid.volume_multiplier")
   CFG_OVERRIDE_DBL(g_GridTakeProfit,"grid.take_profit")

//=== Inventory Management ===
   CFG_OVERRIDE_DBL(g_MaxPosition,"inventory.max_position")
   CFG_OVERRIDE_DBL(g_InventoryTarget,"inventory.target")
   CFG_OVERRIDE_DBL(g_InventorySkewFactor,"inventory.skew_factor")
   CFG_OVERRIDE_BOOL(g_HedgeEnabled,"inventory.hedge_enabled")
   CFG_OVERRIDE_DBL(g_HedgeThreshold,"inventory.hedge_threshold")

//=== Risk Controls ===
   CFG_OVERRIDE_DBL(g_MaxDrawdown,"risk.max_drawdown")
   CFG_OVERRIDE_DBL(g_MaxDailyLoss,"risk.max_daily_loss")
   CFG_OVERRIDE_INT(g_MaxOrdersPerSymbol,"risk.max_orders_per_symbol")
   CFG_OVERRIDE_DBL(g_MaxTotalExposure,"risk.max_total_exposure")
   CFG_OVERRIDE_BOOL(g_RiskHaltOnBreach,"risk.halt_on_breach")
   CFG_OVERRIDE_BOOL(g_CloseOnBreach,"risk.close_on_breach")

//=== Volatility Adjustment ===
   CFG_OVERRIDE_BOOL(g_VolatilityAdjust,"volatility.adjust_enabled")
   CFG_OVERRIDE_INT(g_ATRPeriod,"volatility.atr_period")

   if(config.HasKey("volatility.atr_timeframe"))
     {
      string atfStr=config.GetString("volatility.atr_timeframe","PERIOD_M15");
      g_ATRTimeframe=StrToTimeframe(atfStr);
      Print("[MM][CFG] volatility.atr_timeframe = "+atfStr);
     }
   else
      Print("[MM][WARN] trd.json missing 'volatility.atr_timeframe'. Keeping compiled default.");

   if(config.HasKey("volatility.method"))
     {
      string vmStr=config.GetString("volatility.method","ATR");
      g_VolMethod=StrToVolMethod(vmStr);
      Print("[MM][CFG] volatility.method = "+vmStr);
     }
   else
      Print("[MM][WARN] trd.json missing 'volatility.method'. Keeping compiled default.");

   CFG_OVERRIDE_INT(g_StdDevPeriod,"volatility.stddev_period")

   if(config.HasKey("volatility.stddev_timeframe"))
     {
      string sdtfStr=config.GetString("volatility.stddev_timeframe","PERIOD_H1");
      g_StdDevTimeframe=StrToTimeframe(sdtfStr);
      Print("[MM][CFG] volatility.stddev_timeframe = "+sdtfStr);
     }
   else
      Print("[MM][WARN] trd.json missing 'volatility.stddev_timeframe'. Keeping compiled default.");

//=== Order Settings ===
   CFG_OVERRIDE_INT(g_OrderExpiry,"order_settings.order_expiry")
   CFG_OVERRIDE_INT(g_Slippage,"order_settings.slippage")
   CFG_OVERRIDE_INT(g_Deviation,"order_settings.deviation")
   CFG_OVERRIDE_INT(g_StopLoss,"order_settings.stop_loss")
   CFG_OVERRIDE_INT(g_TakeProfit,"order_settings.take_profit")

   if(config.HasKey("order_settings.filling"))
     {
      string fillStr=config.GetString("order_settings.filling","ORDER_FILLING_FOK");
      g_Filling=StrToFilling(fillStr);
      Print("[MM][CFG] order_settings.filling = "+fillStr);
     }
   else
      Print("[MM][WARN] trd.json missing 'order_settings.filling'. Keeping compiled default.");

//=== Execution Mode ===
   if(config.HasKey("execution_mode"))
     {
      string emStr=config.GetString("execution_mode","LIMIT_ORDER");
      g_ExecutionMode=StrToExecutionMode(emStr);
      Print("[MM][CFG] execution_mode = "+emStr);
     }
   else
      Print("[MM][WARN] trd.json missing 'execution_mode'. Keeping compiled default.");

//=== Quoting Mode ===
   if(config.HasKey("quoting_mode"))
     {
      string qmStr=config.GetString("quoting_mode","B-BOOK");
      if(qmStr=="A-BOOK")
         g_QuoteMode=QUOTE_MODE_ABOOK;
      else if(qmStr=="B-BOOK")
         g_QuoteMode=QUOTE_MODE_BBOOK;
      Print("[MM][CFG] quoting_mode = "+qmStr);
     }
   else
      Print("[MM][WARN] trd.json missing 'quoting_mode'. Keeping compiled default.");

//=== Logging ===
   if(config.HasKey("logging.level"))
     {
      string logStr=config.GetString("logging.level","LOG_LEVEL_VERBOSE");
      g_LogLevel=StrToLogLevel(logStr);
      Print("[MM][CFG] logging.level = "+logStr);
     }
   else
      Print("[MM][WARN] trd.json missing 'logging.level'. Keeping compiled default.");

   if(config.HasKey("logging.output"))
     {
      string logOutStr=config.GetString("logging.output","LOG_OUTPUT_PRINT");
      g_LogOutput=StrToLogOutput(logOutStr);
      Print("[MM][CFG] logging.output = "+logOutStr);
     }
   else
      Print("[MM][WARN] trd.json missing 'logging.output'. Keeping compiled default.");

//=== Per-Symbol Configuration Overrides ===
//--- Parse per_symbol section: iterate symbols and extract override values
   g_PerSymbolCount=0;
   ArrayResize(g_PerSymbolConfigs,0);

   string symList=g_Symbols;
   while(StringLen(symList)>0)
     {
      StringTrimLeft(symList);
      int symPos=StringFind(symList,",");
      string sym;
      if(symPos<0)
        {
         sym=symList;
         symList="";
        }
      else
        {
         sym=StringSubstr(symList,0,symPos);
         symList=StringSubstr(symList,symPos+1);
        }
      StringTrimLeft(sym); StringTrimRight(sym);
      if(StringLen(sym)==0)
         continue;

      //--- Check if this symbol has per-symbol overrides
      if(!config.HasKey3("per_symbol",sym,"max_spread") &&
         !config.HasKey3("per_symbol",sym,"min_quote_distance"))
         continue;  // No overrides for this symbol

      MMSymbolConfig sc;
      sc.symbol=sym;
      sc.baseVolume           =config.GetDouble3("per_symbol",sym,"base_volume",g_BaseVolume);
      sc.quoteSpreadMultiplier=config.GetDouble3("per_symbol",sym,"quote_spread_multiplier",g_QuoteSpreadMultiplier);
      sc.minQuoteDist         =config.GetDouble3("per_symbol",sym,"min_quote_distance",g_MinQuoteDistance);
      sc.maxQuoteDist         =config.GetDouble3("per_symbol",sym,"max_quote_distance",g_MaxQuoteDistance);
      sc.maxSpread            =config.GetInt3("per_symbol",sym,"max_spread",g_MaxSpread);
      sc.maxPosition          =config.GetDouble3("per_symbol",sym,"max_position",g_MaxPosition);
      sc.inventoryTarget      =config.GetDouble3("per_symbol",sym,"inventory_target",g_InventoryTarget);
      sc.inventorySkewFactor  =config.GetDouble3("per_symbol",sym,"inventory_skew_factor",g_InventorySkewFactor);
      sc.gridLevels           =config.GetInt3("per_symbol",sym,"grid_levels",g_GridLevels);
      sc.gridSpacing          =config.GetDouble3("per_symbol",sym,"grid_spacing",g_GridSpacing);
      sc.gridVolumeMultiplier =config.GetDouble3("per_symbol",sym,"grid_volume_multiplier",g_GridVolumeMultiplier);
      sc.atrPeriod            =config.GetInt3("per_symbol",sym,"atr_period",g_ATRPeriod);
      sc.stdDevPeriod         =config.GetInt3("per_symbol",sym,"stddev_period",g_StdDevPeriod);
      sc.stopLoss             =config.GetInt3("per_symbol",sym,"stop_loss",g_StopLoss);
      sc.takeProfit           =config.GetInt3("per_symbol",sym,"take_profit",g_TakeProfit);

      int idx=g_PerSymbolCount;
      ArrayResize(g_PerSymbolConfigs,idx+1);
      g_PerSymbolConfigs[idx]=sc;
      g_PerSymbolCount++;

      Print("[MM][CFG] Per-symbol config loaded for "+sym+
            " baseVol="+DoubleToString(sc.baseVolume,2)+
            " spreadMult="+DoubleToString(sc.quoteSpreadMultiplier,1)+
            " minDist="+DoubleToString(sc.minQuoteDist,1)+
            " maxDist="+DoubleToString(sc.maxQuoteDist,1)+
            " gridSpacing="+DoubleToString(sc.gridSpacing,1)+
            " gridLevels="+(string)sc.gridLevels);
     }

   if(g_PerSymbolCount==0)
      Print("[MM][CFG] No per-symbol overrides found (using global defaults for all symbols)");

#undef CFG_OVERRIDE_STR
#undef CFG_OVERRIDE_DBL
#undef CFG_OVERRIDE_INT
#undef CFG_OVERRIDE_BOOL

   Print("[MM][INFO] trd.json overrides applied.");
  }
//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit(void)
  {
//--- Load trd.json overrides into g_* globals before anything else
   LoadConfigOverrides();

//--- Create logger (uses potentially-overridden g_LogLevel and g_LogOutput)
   g_logger = new MM_Logger();
   g_logger.Init(g_LogLevel, "MM", g_LogOutput);

   g_logger.Info("Market Maker EA starting...");
   g_logger.Info("Symbols: " + g_Symbols);
   g_logger.Info("Magic number: " + (string)g_MagicNumber);
   g_logger.Info("Base volume: " + DoubleToString(g_BaseVolume, 2));

//--- Create and initialize engine
   g_engine = new MM_Engine();
   if(!g_engine.Init())
     {
      g_logger.Error("Engine initialization FAILED");
      delete g_engine;
      g_engine = NULL;
      delete g_logger;
      g_logger = NULL;
      return(INIT_FAILED);
     }

//--- Set timer if using timer mode
   if(g_TradeOnTimer)
     {
      EventSetMillisecondTimer(g_TimerInterval);
      g_logger.Info("Timer mode enabled, interval=" + (string)g_TimerInterval + "ms");
     }

   g_initialized = true;
   g_logger.Info("Market Maker EA initialized successfully");
   return(INIT_SUCCEEDED);
  }
//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   if(g_TradeOnTimer)
      EventKillTimer();

   if(g_engine != NULL)
     {
      g_engine.Deinit();
      delete g_engine;
      g_engine = NULL;
     }

   if(g_logger != NULL)
     {
      g_logger.Info("Market Maker EA stopped. Reason: " + (string)reason);
      delete g_logger;
      g_logger = NULL;
     }

   Comment("");
   g_initialized = false;
  }
//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick(void)
  {
   if(!g_initialized || g_engine == NULL)
      return;

   if(!g_TradeOnTimer)
      g_engine.OnTick();
  }
//+------------------------------------------------------------------+
//| Expert timer function                                            |
//+------------------------------------------------------------------+
void OnTimer(void)
  {
   if(!g_initialized || g_engine == NULL)
      return;

   if(g_TradeOnTimer)
      g_engine.OnTimer();
  }
//+------------------------------------------------------------------+
//| Trade transaction handler                                        |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
  {
//--- Reserved for real-time fill detection
  }
//+------------------------------------------------------------------+
