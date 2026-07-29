//+------------------------------------------------------------------+
//|                                                MM_PriceManager.mqh |
//|                                        Advanced Market Making EA |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024"
#property link      ""
#property version   "1.00"
#include <Trade\SymbolInfo.mqh>
//+------------------------------------------------------------------+
//| Class MM_PriceManager                                            |
//| Purpose: Market data access, fair price calculation, ATR tracking|
//+------------------------------------------------------------------+
class MM_PriceManager
  {
private:
   CSymbolInfo      m_symbolInfo;        // Standard library symbol info
   int              m_atrHandle;         // iATR indicator handle
   int              m_atrPeriod;         // ATR calculation period
   ENUM_VOL_METHOD   m_volMethod;         // Current volatility method (ATR or StdDev)
   int              m_stdDevPeriod;      // StdDev calculation period
   ENUM_TIMEFRAMES   m_stdDevTimeframe;   // StdDev bar timeframe
   double           m_fairPrice;         // Current fair price
   double           m_spreadPoints;      // Current spread in points
   double           m_atrValue;          // Current ATR value
   int              m_digits;            // Symbol price digits
   double           m_point;             // Symbol point size
   double           m_tickSize;          // Symbol tick size
   double           m_baselineATR;       // EMA of ATR for volatility comparison
   datetime         m_lastUpdateTime;    // Last successful update time
   bool             m_initialized;       // Manager ready flag

public:
   void             MM_PriceManager(void);
   void             ~MM_PriceManager(void);
   bool             Init(const string symbol,const int atrPeriod,const ENUM_TIMEFRAMES atrTf,
                          const ENUM_VOL_METHOD volMethod,const int stdDevPeriod,
                          const ENUM_TIMEFRAMES stdDevTf);
   void             Deinit(void);
   bool             Update(void);

   //--- Market data accessors
   double           Bid(void)           const { return(m_symbolInfo.Bid());         }
   double           Ask(void)           const { return(m_symbolInfo.Ask());         }
   double           Mid(void)           const { return((Bid()+Ask())/2.0);          }
   double           Last(void)          const { return(m_symbolInfo.Last());        }
   double           Spread(void)        const { return(m_spreadPoints);             }
   double           ATR(void)           const { return(m_atrValue);                 }
   double           FairPrice(void)     const { return(m_fairPrice);                }
   int              Digits(void)        const { return(m_digits);                   }
   double           Point(void)         const { return(m_point);                    }
   double           TickSize(void)      const { return(m_tickSize);                 }
   string           Name(void)          const { return(m_symbolInfo.Name());        }
   ENUM_VOL_METHOD   VolMethod(void)     const { return(m_volMethod);                }

   //--- Calculations
   double           CalculateFairPrice(const ENUM_FAIR_PRICE priceType);
   bool             CheckSpread(const int maxSpread);
   double           GetVolMultiplier(void);
  };
//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
void MM_PriceManager::MM_PriceManager(void)
  {
   m_atrHandle=INVALID_HANDLE;
   m_atrPeriod=14;
   m_volMethod=VOL_METHOD_ATR;
   m_stdDevPeriod=24;
   m_stdDevTimeframe=PERIOD_H1;
   m_fairPrice=0.0;
   m_spreadPoints=0.0;
   m_atrValue=0.0;
   m_digits=0;
   m_point=0.0;
   m_tickSize=0.0;
   m_baselineATR=0.0;
   m_lastUpdateTime=0;
   m_initialized=false;
  }
//+------------------------------------------------------------------+
//| Destructure                                                       |
//+------------------------------------------------------------------+
void MM_PriceManager::~MM_PriceManager(void)
  {
   Deinit();
  }
//+------------------------------------------------------------------+
//| Initialize price manager for a symbol                            |
//+------------------------------------------------------------------+
bool MM_PriceManager::Init(const string symbol,const int atrPeriod,const ENUM_TIMEFRAMES atrTf,
                           const ENUM_VOL_METHOD volMethod,const int stdDevPeriod,
                           const ENUM_TIMEFRAMES stdDevTf)
  {
//--- Set symbol
   if(!m_symbolInfo.Name(symbol))
     {
      Print(__FUNCTION__+": Failed to set symbol "+symbol);
      return(false);
     }

//--- Select symbol in MarketWatch
   m_symbolInfo.Select(true);

//--- Cache symbol properties
   m_digits=(int)SymbolInfoInteger(symbol,SYMBOL_DIGITS);
   m_point=SymbolInfoDouble(symbol,SYMBOL_POINT);
   m_tickSize=SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_SIZE);
   if(m_tickSize==0.0)
      m_tickSize=m_point;

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("PriceManager.Init("+symbol+") digits="+(string)m_digits+
            " point="+DoubleToString(m_point,m_digits)+
            " tickSize="+DoubleToString(m_tickSize,m_digits));

//--- Store volatility parameters
   m_volMethod=volMethod;
   m_stdDevPeriod=stdDevPeriod;
   m_stdDevTimeframe=stdDevTf;

//--- Create ATR handle (always created; needed as fallback and for logging)
   m_atrPeriod=atrPeriod;
   m_atrHandle=MM_Math::CreateATRHandle(symbol,atrTf,atrPeriod);
   if(m_atrHandle==INVALID_HANDLE)
     {
      Print(__FUNCTION__+": Failed to create ATR handle for "+symbol);
      return(false);
     }

   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][CFG] PriceManager.Init("+symbol+") volMethod="+(volMethod==VOL_METHOD_STDDEV?"STDDEV":"ATR")+
            " atrPeriod="+(string)atrPeriod+" stdDevPeriod="+(string)stdDevPeriod);

//--- Initial data refresh
   if(!Update())
     {
      Print(__FUNCTION__+": Initial update failed for "+symbol);
      return(false);
     }

   m_initialized=true;
   return(true);
  }
//+------------------------------------------------------------------+
//| Deinitialize                                                     |
//+------------------------------------------------------------------+
void MM_PriceManager::Deinit(void)
  {
   if(m_atrHandle!=INVALID_HANDLE)
     {
      IndicatorRelease(m_atrHandle);
      m_atrHandle=INVALID_HANDLE;
     }
   m_initialized=false;
  }
//+------------------------------------------------------------------+
//| Update all market data                                           |
//+------------------------------------------------------------------+
bool MM_PriceManager::Update(void)
  {
   if(!m_initialized && m_atrHandle==INVALID_HANDLE)
      return(false);

   string sym=m_symbolInfo.Name();

//--- Refresh rates from terminal
   if(!m_symbolInfo.RefreshRates())
     {
      if(g_LogLevel>=LOG_LEVEL_VERBOSE) Print("[MM][DEBUG] PriceManager.Update("+sym+") RefreshRates() FAILED");
      return(false);
     }

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("PriceManager.Update("+sym+") RAW Bid="+DoubleToString(Bid(),m_digits)+
            " Ask="+DoubleToString(Ask(),m_digits));

//--- Calculate spread in points
   double spread=Ask()-Bid();
   double prevSpread=m_spreadPoints;
   if(m_point>0.0)
      m_spreadPoints=spread/m_point;

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("PriceManager.Update("+sym+") SPREAD raw="+DoubleToString(spread,m_digits)+
            " pts="+DoubleToString(m_spreadPoints,1)+
            " prev="+DoubleToString(prevSpread,1));

//--- Fetch ATR value (always, for logging/fallback)
   double prevVol=m_atrValue;
   double atrReading=0.0;
   if(m_atrHandle!=INVALID_HANDLE)
     {
      double atrBuffer[];
      ArraySetAsSeries(atrBuffer,true);
      int copied=CopyBuffer(m_atrHandle,0,0,2,atrBuffer);
      if(copied>=2)
         atrReading=atrBuffer[0];
      else if(copied>=1)
         atrReading=atrBuffer[0];
     }

//--- Compute volatility metric (StdDev or ATR) based on selected method
   if(m_volMethod==VOL_METHOD_STDDEV)
     {
      //--- Compute standard deviation of close price deltas
      double close[];
      ArraySetAsSeries(close,true);
      int bars=m_stdDevPeriod+1;
      int copiedClose=CopyClose(sym,m_stdDevTimeframe,0,bars,close);
      if(copiedClose>=bars)
        {
         //--- Compute period-to-period deltas
         double sum=0.0;
         double deltas[];
         ArrayResize(deltas,m_stdDevPeriod);
         for(int i=0; i<m_stdDevPeriod; i++)
           {
            deltas[i]=close[i]-close[i+1];
            sum+=deltas[i];
           }
         double mean=sum/m_stdDevPeriod;

         //--- Compute standard deviation
         double sumSq=0.0;
         for(int i=0; i<m_stdDevPeriod; i++)
            sumSq+=(deltas[i]-mean)*(deltas[i]-mean);
         m_atrValue=MathSqrt(sumSq/m_stdDevPeriod);

         //--- Update baseline (same EMA formula as ATR)
         if(m_baselineATR==0.0)
            m_baselineATR=m_atrValue;
         else
            m_baselineATR=m_baselineATR*0.7+m_atrValue*0.3;

         if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
            g_logger.Trace("PriceManager.Update("+sym+") STDDEV period="+(string)m_stdDevPeriod+
                  " value="+DoubleToString(m_atrValue,m_digits)+
                  " baseline="+DoubleToString(m_baselineATR,m_digits)+
                  " (ATR="+DoubleToString(atrReading,m_digits)+")");
        }
      else
        {
         if(g_LogLevel>=LOG_LEVEL_VERBOSE)
            Print("[MM][WARN] PriceManager.Update("+sym+") StdDev CopyClose failed (got "+(string)copiedClose+
                  " need "+(string)bars+"). Falling back to ATR.");
         //--- Fallback to ATR if StdDev data unavailable
         if(atrReading>0.0)
           {
            m_atrValue=atrReading;
            if(m_baselineATR==0.0)
               m_baselineATR=m_atrValue;
            else
               m_baselineATR=m_baselineATR*0.7+m_atrValue*0.3;
           }
        }
     }
   else  // VOL_METHOD_ATR
     {
      if(atrReading>0.0)
        {
         m_atrValue=atrReading;
         //--- Update baseline ATR (simple EMA)
         if(m_baselineATR==0.0)
            m_baselineATR=m_atrValue;
         else
            m_baselineATR=m_baselineATR*0.7+m_atrValue*0.3;

         if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
            g_logger.Trace("PriceManager.Update("+sym+") ATR copied value="+DoubleToString(m_atrValue,m_digits)+
                  " baseline="+DoubleToString(m_baselineATR,m_digits));
        }
     }

//--- Calculate fair price
   double prevFair=m_fairPrice;
   m_fairPrice=CalculateFairPrice(FAIR_PRICE_MID);

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("PriceManager.Update("+sym+") FAIR prev="+DoubleToString(prevFair,m_digits)+
            " new="+DoubleToString(m_fairPrice,m_digits));

   m_lastUpdateTime=TimeCurrent();

   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG] PriceManager.Update("+sym+") Bid="+DoubleToString(Bid(),m_digits)+
            " Ask="+DoubleToString(Ask(),m_digits)+" spread="+DoubleToString(m_spreadPoints,1)+"pts"+
            " ATR="+DoubleToString(m_atrValue,m_digits)+" fair="+DoubleToString(m_fairPrice,m_digits));

   return(true);
  }
//+------------------------------------------------------------------+
//| Calculate fair price using specified method                      |
//+------------------------------------------------------------------+
double MM_PriceManager::CalculateFairPrice(const ENUM_FAIR_PRICE priceType)
  {
   double result=0.0;
   switch(priceType)
     {
      case FAIR_PRICE_MID:
         result=Mid();
         if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
            g_logger.Trace("PriceManager.CalcFairPrice("+Name()+") MID bid="+DoubleToString(Bid(),m_digits)+
                  " ask="+DoubleToString(Ask(),m_digits)+" -> "+DoubleToString(result,m_digits));
         return(result);

      case FAIR_PRICE_WEIGHTED:
         result=(Bid()*2.0+Ask()+Last())/4.0;
         if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
            g_logger.Trace("PriceManager.CalcFairPrice("+Name()+") WEIGHTED bid="+DoubleToString(Bid(),m_digits)+
                  " ask="+DoubleToString(Ask(),m_digits)+" last="+DoubleToString(Last(),m_digits)+
                  " -> "+DoubleToString(result,m_digits));
         return(result);

      case FAIR_PRICE_LAST:
         result=Last();
         if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
            g_logger.Trace("PriceManager.CalcFairPrice("+Name()+") LAST="+DoubleToString(result,m_digits));
         return(result);

      case FAIR_PRICE_VWAP:
         result=Mid();
         if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
            g_logger.Trace("PriceManager.CalcFairPrice("+Name()+") VWAP(fallback) mid="+DoubleToString(result,m_digits));
         return(result);

      default:
         result=Mid();
         if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
            g_logger.Trace("PriceManager.CalcFairPrice("+Name()+") DEFAULT mid="+DoubleToString(result,m_digits));
         return(result);
     }
  }
//+------------------------------------------------------------------+
//| Check if current spread is within acceptable range               |
//+------------------------------------------------------------------+
bool MM_PriceManager::CheckSpread(const int maxSpread)
  {
   if(maxSpread<=0)
      return(true);
   bool ok=(m_spreadPoints<=maxSpread);
   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG] PriceManager.CheckSpread("+m_symbolInfo.Name()+") spread="+DoubleToString(m_spreadPoints,1)+
            " max="+(string)maxSpread+" -> "+(ok?"PASS":"BLOCKED"));
   return(ok);
  }
//+------------------------------------------------------------------+
//| Calculate volatility multiplier for quote spread adjustment      |
//+------------------------------------------------------------------+
double MM_PriceManager::GetVolMultiplier(void)
  {
   if(m_baselineATR<=0.0 || m_atrValue<=0.0)
     {
      if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
         g_logger.Trace("PriceManager.GetVolMultiplier("+Name()+") ATR unavailable -> 1.0");
      return(1.0);
     }

   double ratio=m_atrValue/m_baselineATR;
   double multiplier=1.0+(ratio-1.0)*0.5;
   double clamped=MM_Math::Clamp(multiplier,0.5,3.0);

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("PriceManager.GetVolMultiplier("+Name()+") ATR="+DoubleToString(m_atrValue,m_digits)+
            " baseline="+DoubleToString(m_baselineATR,m_digits)+
            " ratio="+DoubleToString(ratio,4)+
            " rawMult="+DoubleToString(multiplier,4)+
            " clamped="+DoubleToString(clamped,4));

   return(clamped);
  }
//+------------------------------------------------------------------+
