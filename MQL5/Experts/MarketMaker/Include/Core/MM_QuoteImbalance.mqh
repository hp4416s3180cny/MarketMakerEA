//+------------------------------------------------------------------+
//|                                              MM_QuoteImbalance.mqh |
//|                                        Advanced Market Making EA |
//+------------------------------------------------------------------+
//| Purpose: Bid/Ask change frequency imbalance detector            |
//|          Tracks how often bid vs ask updates within a tick       |
//|          window. Positive = more bid changes (upward pressure),  |
//|          Negative = more ask changes (downward pressure).        |
//|                                                                  |
//| Formula: imbalance = (bidChanges - askChanges) /                 |
//|                      (bidChanges + askChanges)                   |
//|          Range: -1.0 (extreme sell pressure) to                  |
//|                 +1.0 (extreme buy pressure)                      |
//|          Threshold > 0.6 = significant directional bias          |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024"
#property link      ""
#property version   "1.00"
//+------------------------------------------------------------------+
//| Class MM_QuoteImbalance                                          |
//+------------------------------------------------------------------+
class MM_QuoteImbalance
  {
private:
   //--- Ring buffer for bid/ask tick tracking
   int               m_windowSize;        // Number of ticks to sample
   double            m_threshold;         // Imbalance threshold [0.0-1.0]
   bool              m_enabled;           // Runtime enable/disable

   //--- Tick change counters
   int               m_tickCount;         // Total ticks processed
   int               m_bidChanges;        // Bid change count in window
   int               m_askChanges;        // Ask change count in window

   //--- Last seen prices for change detection
   double            m_lastBid;           // Last bid price seen
   double            m_lastAsk;           // Last ask price seen
   bool              m_hasLastPrice;      // True after first tick received

   //--- Current state
   double            m_currentImbalance;  // Current imbalance value
   bool              m_significant;       // True when |imbalance| >= threshold

   //--- Buffered ticks (we store the direction for window calculation)
   int               m_buffer[];          // +1 = bid change, -1 = ask change, 0 = no change
   int               m_bufferIdx;         // Current buffer write position
   int               m_bufferCount;       // Number of valid entries in buffer

public:
   void              MM_QuoteImbalance(void);
   void              ~MM_QuoteImbalance(void);

   //--- Configuration
   void              Configure(const int windowSize,const double threshold);
   void              SetEnabled(const bool enabled) { m_enabled = enabled; }
   bool              IsEnabled(void) const { return(m_enabled); }

   //--- Core update (call on every tick)
   void              OnTick(const double bid,const double ask);

   //--- Query state
   double            GetImbalance(void) const { return(m_currentImbalance); }
   bool              IsSignificant(void) const { return(m_significant); }
   double            GetBias(void) const;
   int               GetTickCount(void) const { return(m_tickCount); }
   int               GetBidChanges(void) const { return(m_bidChanges); }
   int               GetAskChanges(void) const { return(m_askChanges); }
   void              GetStats(int &bidChg,int &askChg,double &imb) const;

private:
   void              Reset(void);
   void              UpdateWindow(const int direction);
   void              Recalculate(void);
  };
//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
void MM_QuoteImbalance::MM_QuoteImbalance(void)
  {
   m_windowSize=50;
   m_threshold=0.6;
   m_enabled=false;
   m_tickCount=0;
   m_bidChanges=0;
   m_askChanges=0;
   m_lastBid=0.0;
   m_lastAsk=0.0;
   m_hasLastPrice=false;
   m_currentImbalance=0.0;
   m_significant=false;
   m_bufferIdx=0;
   m_bufferCount=0;
   ArrayResize(m_buffer,m_windowSize);
   ArrayInitialize(m_buffer,0);
  }
//+------------------------------------------------------------------+
//| Destructor                                                       |
//+------------------------------------------------------------------+
void MM_QuoteImbalance::~MM_QuoteImbalance(void)
  {
   ArrayFree(m_buffer);
  }
//+------------------------------------------------------------------+
//| Configure window size and threshold                              |
//+------------------------------------------------------------------+
void MM_QuoteImbalance::Configure(const int windowSize,const double threshold)
  {
   int ws=(windowSize<MM_IMBALANCE_MIN_TICKS) ? MM_IMBALANCE_MIN_TICKS : windowSize;
   if(ws!=m_windowSize)
     {
      m_windowSize=ws;
      ArrayResize(m_buffer,m_windowSize);
      Reset();
     }
   m_threshold=MM_Math::Clamp(threshold,0.0,1.0);
  }
//+------------------------------------------------------------------+
//| Process a new tick: detect bid/ask changes                       |
//+------------------------------------------------------------------+
void MM_QuoteImbalance::OnTick(const double bid,const double ask)
  {
   if(!m_enabled)
      return;

   //--- Skip invalid prices
   if(bid<=0.0 || ask<=0.0)
      return;

   int direction=0;

   if(!m_hasLastPrice)
     {
      //--- First tick: just record prices, no change detected yet
      m_lastBid=bid;
      m_lastAsk=ask;
      m_hasLastPrice=true;
      direction=0;
     }
   else
     {
      //--- Detect bid change
      if(bid!=m_lastBid)
        {
         direction=1;   // Bid changed
         m_lastBid=bid;
        }

      //--- Detect ask change (can also have bid change simultaneously)
      if(ask!=m_lastAsk)
        {
         if(direction==1)
           {
            //--- Both changed in same tick: direction is ambiguous, record as mixed (0)
            direction=0;
           }
         else
           {
            direction=-1;  // Only ask changed
           }
         m_lastAsk=ask;
        }
     }

   //--- Update the rolling window
   if(direction!=0)
     {
      m_tickCount++;
      UpdateWindow(direction);
      Recalculate();

      if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
        {
         g_logger.Trace("QuoteImbalance tick="+(string)m_tickCount+
               " dir="+(direction>0?"BID":"ASK")+
               " bidChg="+(string)m_bidChanges+
               " askChg="+(string)m_askChanges+
               " imb="+DoubleToString(m_currentImbalance,3)+
               " sig="+(m_significant?"1":"0"));
        }
     }
  }
//+------------------------------------------------------------------+
//| Update the rolling buffer with a new direction                   |
//+------------------------------------------------------------------+
void MM_QuoteImbalance::UpdateWindow(const int direction)
  {
   //--- Add new entry to buffer
   if(m_bufferCount<m_windowSize)
     {
      m_buffer[m_bufferIdx]=direction;
      if(direction>0) m_bidChanges++;
      else if(direction<0) m_askChanges++;
      m_bufferIdx++;
      m_bufferCount++;
     }
   else
     {
      //--- Replace oldest entry
      int oldest=m_buffer[m_bufferIdx];
      //--- Remove oldest from counters
      if(oldest>0) m_bidChanges--;
      else if(oldest<0) m_askChanges--;
      //--- Add new entry
      m_buffer[m_bufferIdx]=direction;
      if(direction>0) m_bidChanges++;
      else if(direction<0) m_askChanges++;
      m_bufferIdx=(m_bufferIdx+1)%m_windowSize;
     }
  }
//+------------------------------------------------------------------+
//| Recalculate imbalance from current counters                      |
//+------------------------------------------------------------------+
void MM_QuoteImbalance::Recalculate(void)
  {
   int total=m_bidChanges+m_askChanges;
   if(total<MM_IMBALANCE_MIN_TICKS)
     {
      m_currentImbalance=0.0;
      m_significant=false;
      return;
     }

   m_currentImbalance=(double)(m_bidChanges-m_askChanges)/(double)total;
   m_significant=(MathAbs(m_currentImbalance)>=m_threshold);
  }
//+------------------------------------------------------------------+
//| Get directional bias: +1=bullish, -1=bearish, 0=neutral         |
//+------------------------------------------------------------------+
double MM_QuoteImbalance::GetBias(void) const
  {
   if(!m_significant)
      return(0.0);
   if(m_currentImbalance>=m_threshold)
      return(1.0);
   if(m_currentImbalance<=-m_threshold)
      return(-1.0);
   return(0.0);
  }
//+------------------------------------------------------------------+
//| Get stats summary                                                |
//+------------------------------------------------------------------+
void MM_QuoteImbalance::GetStats(int &bidChg,int &askChg,double &imb) const
  {
   bidChg=m_bidChanges;
   askChg=m_askChanges;
   imb=m_currentImbalance;
  }
//+------------------------------------------------------------------+
//| Reset all state                                                  |
//+------------------------------------------------------------------+
void MM_QuoteImbalance::Reset(void)
  {
   m_tickCount=0;
   m_bidChanges=0;
   m_askChanges=0;
   m_hasLastPrice=false;
   m_currentImbalance=0.0;
   m_significant=false;
   m_bufferIdx=0;
   m_bufferCount=0;
   ArrayInitialize(m_buffer,0);
  }
//+------------------------------------------------------------------+
