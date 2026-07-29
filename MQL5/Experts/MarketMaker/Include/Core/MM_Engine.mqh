//+------------------------------------------------------------------+


//|                                                      MM_Engine.mqh |


//|                                        Advanced Market Making EA |


//+------------------------------------------------------------------+


#property copyright "Copyright 2024"


#property link      ""


#property version   "1.00"


//+------------------------------------------------------------------+


//| Class MM_Engine                                                  |


//| Purpose: Top-level orchestrator for all EA components            |


//+------------------------------------------------------------------+


class MM_Engine


  {


private:


   //--- Core components


   MM_PriceManager        *m_priceManager[];     // Per-symbol price managers


   MM_OrderManager        *m_orderManager;       // Order management


   MM_RiskManager         *m_riskManager;        // Risk validation


   MM_MultiSymbolManager  *m_multiSymbolMgr;     // Symbol list manager


   MM_MarketMakingStrategy *m_mmStrategy[];      // Per-symbol MM strategies


   MM_GridStrategy        *m_gridStrategy;       // Grid overlay strategy


   MM_InventoryManager    *m_inventoryManager;   // Inventory tracking
   MM_PriceTriggerExecutor *m_priceTriggerExecutor; // Price trigger executor (v2 mode)





   //--- State


   MMEngineState          m_state;               // Engine runtime state


   int                    m_symbolCount;         // Number of active symbols


   bool                   m_initialized;         // Engine initialized flag





public:


   void                   MM_Engine(void);


   void                   ~MM_Engine(void);


   bool                   Init(void);


   void                   Deinit(void);


   void                   OnTick(void);


   void                   OnTimer(void);


   bool                   IsInitialized(void) const { return(m_initialized); }





private:


   bool                   InitComponents(void);


   void                   FreeComponents(void);


   void                   Process(void);


   void                   ProcessSymbol(const int idx);


   void                   UpdateEngineState(void);


   bool                   CheckRiskLimits(void);


   MMSymbolConfig    GetSymbolConfig(const string symbol) const;


  };


//+------------------------------------------------------------------+


//| Constructor                                                      |


//+------------------------------------------------------------------+


void MM_Engine::MM_Engine(void)


  {


   m_symbolCount=0;


   m_initialized=false;


   m_multiSymbolMgr=NULL;


   m_orderManager=NULL;


   m_riskManager=NULL;


   m_gridStrategy=NULL;


   m_inventoryManager=NULL;
   m_priceTriggerExecutor=NULL;


   ZeroMemory(m_state);


  }


//+------------------------------------------------------------------+


//| Destructor                                                       |


//+------------------------------------------------------------------+


void MM_Engine::~MM_Engine(void)


  {


   Deinit();


  }


//+------------------------------------------------------------------+


//| Initialize all components                                        |


//+------------------------------------------------------------------+


bool MM_Engine::Init(void)


  {


//--- Validate inputs


   if(StringLen(g_Symbols)==0)


     {


      Print("[MM][ERROR] No symbols specified");


      return(false);


     }


   if(g_MagicNumber<=0)


     {


      Print("[MM][ERROR] Invalid magic number");


      return(false);


     }


   if(g_BaseVolume<=0.0)


     {


      Print("[MM][ERROR] Invalid base volume");


      return(false);


     }





//--- Initialize components


   if(!InitComponents())


     {


      Print("[MM][ERROR] Component initialization failed");


      FreeComponents();


      return(false);


     }





   m_state.initialized=true;


   m_state.riskHalt=false;


   m_initialized=true;





   Print("[MM] Engine initialized with "+(string)m_symbolCount+" symbols");


   return(true);


  }


//+------------------------------------------------------------------+


//| Deinitialize and cleanup                                         |


//+------------------------------------------------------------------+


void MM_Engine::Deinit(void)


  {


   m_initialized=false;





//--- Cancel all pending orders


   if(CheckPointer(m_orderManager)==POINTER_DYNAMIC)


     {


      m_orderManager.CancelAllOrders();


     }





   FreeComponents();


   Print("[MM] Engine deinitialized");


  }


//+------------------------------------------------------------------+


//| Initialize all sub-components in dependency order                |


//+------------------------------------------------------------------+


bool MM_Engine::InitComponents(void)


  {


//--- 1. Multi-symbol manager


   m_multiSymbolMgr=new MM_MultiSymbolManager();





   MMSymbolConfig defaultConfig;


   defaultConfig.baseVolume          =g_BaseVolume;


   defaultConfig.quoteSpreadMultiplier=g_QuoteSpreadMultiplier;


   defaultConfig.minQuoteDist        =g_MinQuoteDistance;


   defaultConfig.maxQuoteDist        =g_MaxQuoteDistance;


   defaultConfig.maxPosition         =g_MaxPosition;


   defaultConfig.inventoryTarget     =g_InventoryTarget;


   defaultConfig.inventorySkewFactor =g_InventorySkewFactor;


   defaultConfig.gridLevels          =g_GridEnabled ? g_GridLevels : 0;


   defaultConfig.gridSpacing         =g_GridSpacing;


   defaultConfig.gridVolumeMultiplier=g_GridVolumeMultiplier;


   defaultConfig.atrPeriod           =g_ATRPeriod;





   if(!m_multiSymbolMgr.Init(g_Symbols,defaultConfig))


     {


      Print("[MM][ERROR] MultiSymbolManager init failed");


      return(false);


     }





   m_symbolCount=m_multiSymbolMgr.GetCount();





//--- 2. Price managers (one per symbol)


   ArrayResize(m_priceManager,m_symbolCount);


   for(int i=0; i<m_symbolCount; i++)


     {


      string symbol=m_multiSymbolMgr.GetSymbol(i);


      m_priceManager[i]=new MM_PriceManager();


      if(!m_priceManager[i].Init(symbol,g_ATRPeriod,g_ATRTimeframe,
                                 g_VolMethod,g_StdDevPeriod,g_StdDevTimeframe))


        {


         Print("[MM][ERROR] PriceManager init failed for "+symbol);


         return(false);


        }


      Print("[MM] PriceManager ready for "+symbol+


            " digits="+(string)m_priceManager[i].Digits()+


            " point="+DoubleToString(m_priceManager[i].Point(),(int)m_priceManager[i].Digits()));


     }





//--- 3. Order manager


   m_orderManager=new MM_OrderManager();


   m_orderManager.Init(g_MagicNumber);


   m_orderManager.SetSlippage(g_Slippage);


   m_orderManager.SetDeviation(g_Deviation);


   m_orderManager.SetTypeFilling(g_Filling);


   Print("[MM] OrderManager ready, magic="+(string)g_MagicNumber);





//--- 4. Risk manager


   m_riskManager=new MM_RiskManager();


   m_riskManager.Init(g_MaxDrawdown,g_MaxDailyLoss,


                      g_MaxTotalExposure,g_MaxOrdersPerSymbol);


   Print("[MM] RiskManager ready");





//--- 5. Market making strategies (one per symbol)


   ArrayResize(m_mmStrategy,m_symbolCount);


   for(int i=0; i<m_symbolCount; i++)


     {


      string symbol=m_multiSymbolMgr.GetSymbol(i);


      m_mmStrategy[i]=new MM_MarketMakingStrategy();


      m_mmStrategy[i].SetManagers(m_priceManager[i],m_orderManager,m_riskManager);


      //--- Apply per-symbol config overrides (fall back to global g_* defaults)


      {


       string symName=m_multiSymbolMgr.GetSymbol(i);


       MMSymbolConfig sc=GetSymbolConfig(symName);


       double useMult  =(StringLen(sc.symbol)>0) ? sc.quoteSpreadMultiplier : g_QuoteSpreadMultiplier;


       double useMinDist=(StringLen(sc.symbol)>0) ? sc.minQuoteDist         : g_MinQuoteDistance;


       double useMaxDist=(StringLen(sc.symbol)>0) ? sc.maxQuoteDist         : g_MaxQuoteDistance;


       double useVol    =(StringLen(sc.symbol)>0) ? sc.baseVolume           : g_BaseVolume;


       double useMaxPos =(StringLen(sc.symbol)>0) ? sc.maxPosition          : g_MaxPosition;


       double useInvTgt =(StringLen(sc.symbol)>0) ? sc.inventoryTarget      : g_InventoryTarget;


       double useSkewFac=(StringLen(sc.symbol)>0) ? sc.inventorySkewFactor  : g_InventorySkewFactor;


       int    useATR    =(StringLen(sc.symbol)>0) ? sc.atrPeriod            : g_ATRPeriod;


       int    useSL     =(StringLen(sc.symbol)>0) ? sc.stopLoss   : g_StopLoss;


       int    useTP     =(StringLen(sc.symbol)>0) ? sc.takeProfit : g_TakeProfit;





       if(StringLen(sc.symbol)>0 && g_LogLevel>=LOG_LEVEL_VERBOSE)


          Print("[MM][CFG] Symbol "+symName+" uses per-symbol config: mult="+DoubleToString(useMult,1)+


                " minDist="+DoubleToString(useMinDist,1)+" maxDist="+DoubleToString(useMaxDist,1)+


                " vol="+DoubleToString(useVol,2)+" maxPos="+DoubleToString(useMaxPos,2));





       m_mmStrategy[i].SetImbalanceParams(g_QuoteImbalanceEnabled,
                                          g_ImbalanceWindowTicks,
                                          g_ImbalanceThreshold);
       m_mmStrategy[i].SetParams(g_FairPriceType,useMult,


                                 useMinDist,useMaxDist,


                                 useVol,useMaxPos,


                                 useInvTgt,useSkewFac,


                                 g_QuoteRefreshSec,g_VolatilityAdjust,


                                 useSL,useTP,
                                 g_QuoteMaxAgeSec);


      m_mmStrategy[i].SetQuoteMode(g_QuoteMode);


      }


      m_mmStrategy[i].Init();


      Print("[MM] MMStrategy ready for "+symbol);


     }





//--- 6. Grid strategy


   m_gridStrategy=new MM_GridStrategy();


   if(m_symbolCount>0)


     {


      m_gridStrategy.SetManagers(m_priceManager[0],m_orderManager,m_riskManager);


      m_gridStrategy.SetParams(g_GridEnabled,g_GridLevels,


                               g_GridSpacing,g_GridVolumeMultiplier,


                               g_BaseVolume,
                               g_QuoteMaxAgeSec);


      m_gridStrategy.Init();


     }


   Print("[MM] GridStrategy ready");





//--- 7. Inventory manager


   m_inventoryManager=new MM_InventoryManager();


   m_inventoryManager.Init(m_symbolCount,g_MaxPosition,


                           g_HedgeEnabled,g_HedgeThreshold,


                           m_orderManager);


   Print("[MM] InventoryManager ready");

//--- 8. Price trigger executor (v2 mode)
   m_priceTriggerExecutor=new MM_PriceTriggerExecutor();
   m_priceTriggerExecutor.Init(m_orderManager,g_MagicNumber,g_Deviation>0?g_Deviation:5);
   Print("[MM] PriceTriggerExecutor ready, maxDeviation="+(string)(g_Deviation>0?g_Deviation:5)+"pts");

   //--- Wire executor into all strategies
   for(int i=0; i<m_symbolCount; i++)
     {
      if(CheckPointer(m_mmStrategy[i])==POINTER_DYNAMIC)
         m_mmStrategy[i].SetPriceTriggerExecutor(m_priceTriggerExecutor);
     }





//--- Initial sync and inventory


   m_orderManager.SyncWithTerminal();


   for(int i=0; i<m_symbolCount; i++)


     {


      string symbol=m_multiSymbolMgr.GetSymbol(i);


      m_inventoryManager.Update(i,symbol);


     }





   return(true);


  }


//+------------------------------------------------------------------+


//| Free all allocated components in reverse order                   |


//+------------------------------------------------------------------+


void MM_Engine::FreeComponents(void)


  {


//--- Free strategies


   for(int i=0; i<ArraySize(m_mmStrategy); i++)


     {


      if(CheckPointer(m_mmStrategy[i])==POINTER_DYNAMIC)


         delete m_mmStrategy[i];


     }


   ArrayResize(m_mmStrategy,0);





   if(CheckPointer(m_gridStrategy)==POINTER_DYNAMIC)


      delete m_gridStrategy;
   if(CheckPointer(m_priceTriggerExecutor)==POINTER_DYNAMIC)
      delete m_priceTriggerExecutor;






//--- Free managers


   if(CheckPointer(m_inventoryManager)==POINTER_DYNAMIC)


      delete m_inventoryManager;


   if(CheckPointer(m_riskManager)==POINTER_DYNAMIC)


      delete m_riskManager;


   if(CheckPointer(m_orderManager)==POINTER_DYNAMIC)


      delete m_orderManager;


   if(CheckPointer(m_multiSymbolMgr)==POINTER_DYNAMIC)


      delete m_multiSymbolMgr;





//--- Free price managers


   for(int i=0; i<ArraySize(m_priceManager); i++)


     {


      if(CheckPointer(m_priceManager[i])==POINTER_DYNAMIC)


         delete m_priceManager[i];


     }


   ArrayResize(m_priceManager,0);





   m_symbolCount=0;


  }


//+------------------------------------------------------------------+


//| Tick handler                                                     |


//+------------------------------------------------------------------+


void MM_Engine::OnTick(void)


  {


   if(!m_initialized)


      return;





   Process();


  }


//+------------------------------------------------------------------+


//| Timer handler                                                    |


//+------------------------------------------------------------------+


void MM_Engine::OnTimer(void)


  {


   if(!m_initialized)


      return;





   Process();


  }


//+------------------------------------------------------------------+


//| Main processing cycle                                            |


//+------------------------------------------------------------------+


void MM_Engine::Process(void)


  {


   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)


      g_logger.Trace("Engine.Process START symbols="+(string)m_symbolCount+


            " t="+(string)TimeCurrent());





   Print("[MM][TICK] Process() starting, symbols="+(string)m_symbolCount);

//--- Process price triggers first (v2 mode)
   if(m_priceTriggerExecutor!=NULL)
      m_priceTriggerExecutor.OnTick();





//--- Pre-cycle risk check


   if(!CheckRiskLimits())


     {


      Print("[MM][TICK] risk check failed, riskHalt="+(string)m_state.riskHalt);


      if(m_state.riskHalt)


         return;


     }





//--- Process each symbol


   for(int i=0; i<m_symbolCount; i++)


     {


      Print("[MM][TICK] processing symbol idx="+(string)i+"/"+(string)(m_symbolCount-1));


      ProcessSymbol(i);


     }





//--- Update engine-level state


   UpdateEngineState();





   //--- Visual mode chart overlay


   string chartText="[MM] Market Maker EA\n";


   chartText+="State: "+(m_state.riskHalt?"HALTED":"Running")+"\n";


   for(int i=0; i<m_symbolCount && i<10; i++)


     {


      string sym=m_multiSymbolMgr.GetSymbol(i);


      double bid=m_priceManager[i].Bid();


      double ask=m_priceManager[i].Ask();


      double spread=m_priceManager[i].Spread();


      double atr=m_priceManager[i].ATR();


      double volMult=m_priceManager[i].GetVolMultiplier();


      double fair=m_priceManager[i].CalculateFairPrice(FAIR_PRICE_MID);


      double qBid=m_mmStrategy[i].BidPrice();


      double qAsk=m_mmStrategy[i].AskPrice();


      chartText+=sym+


                " bid="+DoubleToString(bid,m_priceManager[i].Digits())+


                " ask="+DoubleToString(ask,m_priceManager[i].Digits())+


                " spread="+DoubleToString(spread,1)+


                " ATR="+DoubleToString(atr,m_priceManager[i].Digits())+


                " volM="+DoubleToString(volMult,2)+


                "\n fair="+DoubleToString(fair,m_priceManager[i].Digits())+


                " qBid="+DoubleToString(qBid,m_priceManager[i].Digits())+


                " qAsk="+DoubleToString(qAsk,m_priceManager[i].Digits())+"\n";


     }


   Comment(chartText);





   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)


      g_logger.Trace("Engine.Process END t="+(string)TimeCurrent());





   Print("[MM][TICK] cycle complete");


  }


//+------------------------------------------------------------------+


//| Process a single symbol through the complete MM cycle            |


//+------------------------------------------------------------------+


void MM_Engine::ProcessSymbol(const int idx)


  {


   if(idx<0 || idx>=m_symbolCount)


      return;


   if(idx>=ArraySize(m_priceManager) || idx>=ArraySize(m_mmStrategy))


      return;





   MM_PriceManager *pm=m_priceManager[idx];


   MM_MarketMakingStrategy *strategy=m_mmStrategy[idx];





   if(pm==NULL || strategy==NULL)


      return;





   string sym=(m_multiSymbolMgr!=NULL ? m_multiSymbolMgr.GetSymbol(idx) : "?");





   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)


      g_logger.Trace("Engine.ProcessSymbol("+sym+") START");





//--- 1. Update market data


   if(!pm.Update())


     {


      Print("[MM][TICK] ProcessSymbol("+sym+") market data update failed");


      return;


     }





//--- 2. Spread gate 鈥?skip if spread too wide (per-symbol override if available)


   int useMaxSpread=g_MaxSpread;


   MMSymbolConfig sc=GetSymbolConfig(sym);


   if(StringLen(sc.symbol)>0 && sc.maxSpread>0)


      useMaxSpread=sc.maxSpread;


   if(!pm.CheckSpread(useMaxSpread))


     {


      Print("[MM][TICK] ProcessSymbol("+sym+") spread gate FAILED, spread="+DoubleToString(pm.Spread(),1)+" max="+(string)useMaxSpread);


      if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)


         g_logger.Trace("Engine.ProcessSymbol("+sym+") spread="+DoubleToString(pm.Spread(),1)+" max="+(string)useMaxSpread+" -> BLOCKED");


      return;


     }





//--- 3. Calculate quotes (fair price -> dynamic spread -> inventory skew)


   Print("[MM][TICK] ProcessSymbol("+sym+") calculating quotes");


   strategy.CalculateQuotes(idx);





//--- 4. Refresh orders (sync terminal, place/modify/cancel)


   Print("[MM][TICK] ProcessSymbol("+sym+") refreshing orders");


   strategy.RefreshOrders(idx);





//--- 5. Grid overlay


   if(g_GridEnabled && m_gridStrategy!=NULL)


     {


      Print("[MM][TICK] ProcessSymbol("+sym+") processing grid");


      m_gridStrategy.CalculateQuotes(idx);


      m_gridStrategy.RefreshOrders(idx);


     }





//--- 6. Update inventory state


   if(m_inventoryManager!=NULL)


     {


      string symbol=m_multiSymbolMgr.GetSymbol(idx);


      m_inventoryManager.Update(idx,symbol);


     }





   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)


      g_logger.Trace("Engine.ProcessSymbol("+sym+") END");


  }


//+------------------------------------------------------------------+


//| Update engine-level aggregate state                              |


//+------------------------------------------------------------------+


void MM_Engine::UpdateEngineState(void)


  {


   if(m_riskManager==NULL)


      return;





   m_state.currentDrawdownPct=m_riskManager.GetCurrentDrawdownPct();


   m_state.dailyLossPct=m_riskManager.GetDailyLossPct();


   m_state.totalOpenOrders=m_orderManager!=NULL ? m_orderManager.TotalOpenOrders() : 0;


   m_state.totalExposure=m_riskManager.GetTotalExposure();





   if(g_LogLevel>=LOG_LEVEL_VERBOSE)


      Print("[MM][DEBUG] EngineState drawdown="+DoubleToString(m_state.currentDrawdownPct,2)+


            "% dailyLoss="+DoubleToString(m_state.dailyLossPct,2)+


            "% orders="+(string)m_state.totalOpenOrders+


            " exposure="+DoubleToString(m_state.totalExposure,2));


  }


//+------------------------------------------------------------------+


//| Check risk limits, set halt flag if breached                     |


//+------------------------------------------------------------------+


bool MM_Engine::CheckRiskLimits(void)


  {


   if(m_riskManager==NULL)


      return(true);





   double checkDD=m_riskManager.GetCurrentDrawdownPct();


   double checkDL=m_riskManager.GetDailyLossPct();





   if(g_LogLevel>=LOG_LEVEL_VERBOSE)


      Print("[MM][DEBUG] CheckRiskLimits() drawdown="+DoubleToString(checkDD,2)+


            "% dailyLoss="+DoubleToString(checkDL,2)+"%");





   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)


      g_logger.Trace("Engine.CheckRiskLimits dd="+DoubleToString(checkDD,2)+


            "% dl="+DoubleToString(checkDL,2)+


            "% ddLimit="+DoubleToString(g_MaxDrawdown,2)+


            "% dlLimit="+DoubleToString(g_MaxDailyLoss,2)+


            "% halt="+(g_RiskHaltOnBreach?"1":"0")+


            " close="+(g_CloseOnBreach?"1":"0"));





   bool breached=false;





   if(m_riskManager.IsDrawdownBreached())


     {


      Print("[MM][RISK] DRAWDOWN LIMIT BREACHED: "+


            DoubleToString(m_riskManager.GetCurrentDrawdownPct(),2)+"%");


      breached=true;


     }





   if(m_riskManager.IsDailyLossBreached())


     {


      Print("[MM][RISK] DAILY LOSS LIMIT BREACHED: "+


            DoubleToString(m_riskManager.GetDailyLossPct(),2)+"%");


      breached=true;


     }





   if(breached)


     {


      if(g_RiskHaltOnBreach)


        {


         m_state.riskHalt=true;


         Print("[MM][RISK] Trading halted due to risk limit breach");


         if(g_LogLevel>=LOG_LEVEL_VERBOSE) Print("[MM][DEBUG] CheckRiskLimits() riskHalt=TRUE");





         if(g_CloseOnBreach)


           {


            Print("[MM][RISK] Flattening all positions...");


            if(m_orderManager!=NULL)


               m_orderManager.CancelAllOrders();


           }


        }


      return(false);


     }





   if(g_LogLevel>=LOG_LEVEL_VERBOSE) Print("[MM][DEBUG] CheckRiskLimits() PASS");


   return(true);


  }





//+------------------------------------------------------------------+


//| Find per-symbol config overrides by symbol name                  |


//+------------------------------------------------------------------+


MMSymbolConfig MM_Engine::GetSymbolConfig(const string symbol) const


  {


   MMSymbolConfig empty={};


   if(g_PerSymbolCount<=0)


      return(empty);


   for(int i=0; i<g_PerSymbolCount; i++)


     {


      if(g_PerSymbolConfigs[i].symbol==symbol)


         return(g_PerSymbolConfigs[i]);


     }


   return(empty);


  }


//+------------------------------------------------------------------+


//+------------------------------------------------------------------+




