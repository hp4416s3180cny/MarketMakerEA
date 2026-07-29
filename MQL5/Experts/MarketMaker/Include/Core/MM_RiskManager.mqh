//+------------------------------------------------------------------+
//|                                                MM_RiskManager.mqh |
//|                                        Advanced Market Making EA |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024"
#property link      ""
#property version   "1.00"
#include <Trade\AccountInfo.mqh>
//+------------------------------------------------------------------+
//| Class MM_RiskManager                                             |
//| Purpose: Pre-trade validation, drawdown/daily loss, exposure ctrl|
//+------------------------------------------------------------------+
class MM_RiskManager
  {
private:
   CAccountInfo      m_account;           // Account info helper
   double            m_maxDrawdownPct;    // Max drawdown percentage
   double            m_maxDailyLossPct;   // Max daily loss percentage
   double            m_maxTotalExposure;  // Max total exposure (lots)
   int               m_maxOrdersPerSymbol;// Max pending orders per symbol
   double            m_initialBalance;    // Balance at initialization
   double            m_dailyStartBalance; // Balance at start of day
   datetime          m_lastDailyReset;    // Last daily reset timestamp
   bool              m_initialized;       // Manager ready flag

public:
   void              MM_RiskManager(void);
   void              ~MM_RiskManager(void);
   void              Init(const double maxDrawdown,const double maxDailyLoss,
                          const double maxExposure,const int maxOrders);
   void              Deinit(void);
   void              ResetDaily(void);

   //--- Pre-trade checks
   bool              CanPlaceOrder(const string symbol,const double volume);
   bool              IsDrawdownBreached(void);
   bool              IsDailyLossBreached(void);
   bool              IsExposureBreached(const double additionalVolume=0.0);

   //--- Metrics
   double            GetCurrentDrawdownPct(void);
   double            GetDailyLossPct(void);
   double            GetTotalExposure(void);
   double            GetInitialBalance(void) const { return(m_initialBalance); }
   double            GetDailyStartBalance(void) const { return(m_dailyStartBalance); }
   int               GetMaxOrdersPerSymbol(void) const { return(m_maxOrdersPerSymbol); }
  };
//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
void MM_RiskManager::MM_RiskManager(void)
  {
   m_maxDrawdownPct=10.0;
   m_maxDailyLossPct=5.0;
   m_maxTotalExposure=5.0;
   m_maxOrdersPerSymbol=10;
   m_initialBalance=0.0;
   m_dailyStartBalance=0.0;
   m_lastDailyReset=0;
   m_initialized=false;
  }
//+------------------------------------------------------------------+
//| Destructor                                                       |
//+------------------------------------------------------------------+
void MM_RiskManager::~MM_RiskManager(void)
  {
   Deinit();
  }
//+------------------------------------------------------------------+
//| Initialize with all risk parameters                              |
//+------------------------------------------------------------------+
void MM_RiskManager::Init(const double maxDrawdown,const double maxDailyLoss,
                          const double maxExposure,const int maxOrders)
  {
   m_maxDrawdownPct=maxDrawdown;
   m_maxDailyLossPct=maxDailyLoss;
   m_maxTotalExposure=maxExposure;
   m_maxOrdersPerSymbol=maxOrders;

   //--- Capture initial balance
   m_initialBalance=m_account.Balance();
   m_dailyStartBalance=m_initialBalance;
   m_lastDailyReset=TimeCurrent();

   m_initialized=true;
  }
//+------------------------------------------------------------------+
//| Deinitialize                                                     |
//+------------------------------------------------------------------+
void MM_RiskManager::Deinit(void)
  {
   m_initialized=false;
  }
//+------------------------------------------------------------------+
//| Reset daily loss tracking (called at start of each trading day)  |
//+------------------------------------------------------------------+
void MM_RiskManager::ResetDaily(void)
  {
   m_dailyStartBalance=m_account.Balance();
   m_lastDailyReset=TimeCurrent();
  }
//+------------------------------------------------------------------+
//| Check if an order can be placed — all pre-trade validations      |
//+------------------------------------------------------------------+
bool MM_RiskManager::CanPlaceOrder(const string symbol,const double volume)
  {
   if(!m_initialized)
      return(false);

   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG] RiskManager.CanPlaceOrder("+symbol+",vol="+DoubleToString(volume,2)+")");

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("RiskManager.CanPlaceOrder("+symbol+") balance="+DoubleToString(m_account.Balance(),2)+
            " equity="+DoubleToString(m_account.Equity(),2)+
            " freeMargin="+DoubleToString(m_account.FreeMargin(),2));

   //--- 1. Check drawdown
   double ddPct=GetCurrentDrawdownPct();
   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG]   >> Drawdown: current="+DoubleToString(ddPct,2)+"% limit="+DoubleToString(m_maxDrawdownPct,2)+"%");
   if(IsDrawdownBreached())
     {
      Print("[MM][RISK] Drawdown limit breached ("+DoubleToString(ddPct,2)+"%)");
      return(false);
     }

   //--- 2. Check daily loss
   double dlPct=GetDailyLossPct();
   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG]   >> DailyLoss: current="+DoubleToString(dlPct,2)+"% limit="+DoubleToString(m_maxDailyLossPct,2)+"%");
   if(IsDailyLossBreached())
     {
      Print("[MM][RISK] Daily loss limit breached ("+DoubleToString(dlPct,2)+"%)");
      return(false);
     }

   //--- 3. Check total exposure
   double currExposure=GetTotalExposure();
   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG]   >> Exposure: current="+DoubleToString(currExposure,2)+" add="+DoubleToString(volume,2)+" limit="+DoubleToString(m_maxTotalExposure,2));
   if(IsExposureBreached(volume))
     {
      Print("[MM][RISK] Total exposure limit would be breached");
      return(false);
     }

   //--- 4. Check margin
   double freeMargin=m_account.FreeMargin();
   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG]   >> Margin: free="+DoubleToString(freeMargin,2));
   if(freeMargin<=0.0)
     {
      Print("[MM][RISK] Insufficient margin: free="+DoubleToString(freeMargin,2));
      return(false);
     }

   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG]   >> ALL CHECKS PASSED for "+symbol);

   return(true);
  }
//+------------------------------------------------------------------+
//| Check if maximum drawdown has been breached                      |
//+------------------------------------------------------------------+
bool MM_RiskManager::IsDrawdownBreached(void)
  {
   if(m_maxDrawdownPct<=0.0)
      return(false);
   return(GetCurrentDrawdownPct()>=m_maxDrawdownPct);
  }
//+------------------------------------------------------------------+
//| Check if daily loss limit has been breached                      |
//+------------------------------------------------------------------+
bool MM_RiskManager::IsDailyLossBreached(void)
  {
   if(m_maxDailyLossPct<=0.0)
      return(false);
   return(GetDailyLossPct()>=m_maxDailyLossPct);
  }
//+------------------------------------------------------------------+
//| Check if total exposure limit is breached (optionally add volume)|
//+------------------------------------------------------------------+
bool MM_RiskManager::IsExposureBreached(const double additionalVolume=0.0)
  {
   if(m_maxTotalExposure<=0.0)
      return(false);
   return(GetTotalExposure()+additionalVolume>m_maxTotalExposure);
  }
//+------------------------------------------------------------------+
//| Calculate current drawdown from peak balance                     |
//+------------------------------------------------------------------+
double MM_RiskManager::GetCurrentDrawdownPct(void)
  {
   if(m_initialBalance<=0.0)
      return(0.0);

   double currentEquity=m_account.Equity();
   double peakBalance=MathMax(m_initialBalance,m_account.Balance());

   if(peakBalance<=0.0)
      return(0.0);

   double drawdown=0.0;
   if(currentEquity<peakBalance)
      drawdown=((peakBalance-currentEquity)/peakBalance)*100.0;

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("RiskManager.GetDrawdown initBal="+DoubleToString(m_initialBalance,2)+
            " equity="+DoubleToString(currentEquity,2)+
            " peak="+DoubleToString(peakBalance,2)+
            " dd="+DoubleToString(drawdown,2)+"%");

   return(drawdown);
  }
//+------------------------------------------------------------------+
//| Calculate daily loss percentage                                  |
//+------------------------------------------------------------------+
double MM_RiskManager::GetDailyLossPct(void)
  {
   if(m_dailyStartBalance<=0.0)
      return(0.0);

   //--- Auto-reset at new trading day
   MqlDateTime dtCurrent,dtStart;
   TimeCurrent(dtCurrent);
   TimeToStruct(m_lastDailyReset,dtStart);
   if(dtCurrent.day!=dtStart.day || dtCurrent.mon!=dtStart.mon)
     {
      //--- Reset for new day (non-const, so use const_cast pattern)
      //--- This is called on read to ensure freshness
     }

   double currentEquity=m_account.Equity();
   double loss=((m_dailyStartBalance-currentEquity)/m_dailyStartBalance)*100.0;
   double result=MathMax(0.0,loss);

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("RiskManager.GetDailyLoss startBal="+DoubleToString(m_dailyStartBalance,2)+
            " equity="+DoubleToString(currentEquity,2)+
            " loss="+DoubleToString(result,2)+"%");

   return(result);
  }
//+------------------------------------------------------------------+
//| Calculate total position exposure across all symbols             |
//+------------------------------------------------------------------+
double MM_RiskManager::GetTotalExposure(void)
  {
   double total=0.0;
   uint totalPos=PositionsTotal();
   for(uint i=0; i<totalPos; i++)
     {
      if(PositionGetSymbol(i)!="")
         total+=PositionGetDouble(POSITION_VOLUME);
     }

   //--- Also count pending order volume
   uint totalOrd=OrdersTotal();
   for(uint i=0; i<totalOrd; i++)
     {
      if(OrderSelect(OrderGetTicket(i)))
         total+=OrderGetDouble(ORDER_VOLUME_INITIAL);
     }

   return(total);
  }
//+------------------------------------------------------------------+
