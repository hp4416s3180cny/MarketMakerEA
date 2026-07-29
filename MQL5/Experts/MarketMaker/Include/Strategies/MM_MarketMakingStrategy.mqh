//+------------------------------------------------------------------+
//|                                       MM_MarketMakingStrategy.mqh |
//|                                        Advanced Market Making EA |
//+------------------------------------------------------------------+
#include "../Core/MM_QuoteImbalance.mqh"
#property copyright "Copyright 2024"
#property link      ""
#property version   "1.00"
//+------------------------------------------------------------------+
//| Class MM_MarketMakingStrategy                                    |
//| Purpose: Core bilateral quoting algorithm with dynamic spread,   |
//|          volatility adjustment, and inventory skew               |
//+------------------------------------------------------------------+
class MM_MarketMakingStrategy : public MM_BaseStrategy
  {
private:
   //--- Per-symbol quote state
   double            m_desiredBidPrice;   // Calculated bid limit price
   double            m_desiredAskPrice;   // Calculated ask limit price
   double            m_baseVolume;        // Base order volume
   double            m_spreadMultiplier;  // Spread multiplier for quoting
   double            m_minQuoteDist;      // Minimum quote distance (points)
   double            m_maxQuoteDist;      // Maximum quote distance (points)
   double            m_maxPosition;       // Max position per symbol (lots)
   double            m_inventoryTarget;   // Target inventory level
   double            m_inventorySkewFactor; // Skew aggressiveness
   double            m_stopLossPts;       // Stop loss in points
   double            m_takeProfitPts;     // Take profit in points
   int               m_refreshInterval;   // Quote refresh interval (seconds)
   int               m_quoteMaxAgeSec;    // Max order age before cancel (seconds, 0=off)
   datetime          m_lastRefreshTime;   // Last full refresh timestamp
   ENUM_FAIR_PRICE   m_fairPriceType;     // Fair price calculation method
   bool              m_volatilityAdjust;  // Enable volatility adjustment
   string            m_symbol;            // Trading symbol
   int               m_digits;            // Symbol digits
   double            m_point;             // Symbol point
   MM_QuoteImbalance m_quoteImbalance;    // Bid/Ask imbalance detector
   ENUM_QUOTE_MODE   m_quoteMode;         // A-Book or B-Book quoting
   MM_PriceTriggerExecutor *m_priceTriggerExecutor; // Price trigger executor (v2 mode)

public:
   void              MM_MarketMakingStrategy(void);
   void              ~MM_MarketMakingStrategy(void);
   void              Init(void) override;
   void              Deinit(void) override;
   void              SetParams(const ENUM_FAIR_PRICE fairType,const double spreadMult,
                               const double minDist,const double maxDist,
                               const double volume,const double maxPos,
                               const double inventoryTarget,const double skewFactor,
                               const int refreshSec,const bool volAdjust,
                               const double slPts,const double tpPts,
                               const int quoteMaxAgeSec=0);
   void              SetQuoteMode(const ENUM_QUOTE_MODE mode);
   void              SetPriceTriggerExecutor(MM_PriceTriggerExecutor *executor) { m_priceTriggerExecutor=executor; }
   void              SetImbalanceParams(const bool enabled,const int windowTicks,const double threshold);
   void              CalculateQuotes(const int symbolIdx) override;
   void              RefreshOrders(const int symbolIdx) override;
   void              OnOrderFilled(const ulong ticket,const string symbol,
                                   const bool isBuy,const double volume) override;

   //--- Accessors
   double            BidPrice(void) const { return(m_desiredBidPrice); }
   double            AskPrice(void) const { return(m_desiredAskPrice); }

private:
   double            CalculateQuoteSpread(const double currentSpread,const double volMultiplier);
   double            ApplyInventorySkew(const double basePrice,const bool isBuy);
   void              ApplyImbalanceBias(double &bidPrice,double &askPrice);
   bool              IsRefreshDue(void);
   double            CalculateSL(const bool isBuy,const double price);
   double            CalculateTP(const bool isBuy,const double price);
   void              CancelOutdatedBaseOrders(void);
  };
//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
void MM_MarketMakingStrategy::MM_MarketMakingStrategy(void)
  {
   m_desiredBidPrice=0.0;
   m_desiredAskPrice=0.0;
   m_baseVolume=0.01;
   m_spreadMultiplier=2.5;
   m_minQuoteDist=10.0;
   m_maxQuoteDist=200.0;
   m_maxPosition=1.0;
   m_inventoryTarget=0.0;
   m_inventorySkewFactor=0.5;
   m_stopLossPts=0.0;
   m_takeProfitPts=0.0;
   m_refreshInterval=5;
   m_quoteMaxAgeSec=0;
   m_lastRefreshTime=0;
   m_fairPriceType=FAIR_PRICE_MID;
   m_volatilityAdjust=false;
   m_quoteMode=QUOTE_MODE_BBOOK;
   m_digits=0;
   m_point=0.0;
  }
//+------------------------------------------------------------------+
//| Destructor                                                       |
//+------------------------------------------------------------------+
void MM_MarketMakingStrategy::~MM_MarketMakingStrategy(void)
  {
   Deinit();
  }
//+------------------------------------------------------------------+
//| Initialize strategy parameters                                   |
//+------------------------------------------------------------------+
void MM_MarketMakingStrategy::Init(void)
  {
   if(m_priceManager==NULL)
      return;

   m_symbol=m_priceManager.Name();
   m_digits=m_priceManager.Digits();
   m_point=m_priceManager.Point();
   m_lastRefreshTime=TimeCurrent();

   Print("[MM][STRATEGY] MarketMaking initialized for "+m_symbol);
  }
//+------------------------------------------------------------------+
//| Set all strategy parameters                                      |
//+------------------------------------------------------------------+
void MM_MarketMakingStrategy::SetParams(const ENUM_FAIR_PRICE fairType,const double spreadMult,
                                        const double minDist,const double maxDist,
                                        const double volume,const double maxPos,
                                        const double inventoryTarget,const double skewFactor,
                                        const int refreshSec,const bool volAdjust,
                                        const double slPts,const double tpPts,
                                        const int quoteMaxAgeSec=0)
  {
   m_fairPriceType=fairType;
   m_spreadMultiplier=spreadMult;
   m_minQuoteDist=minDist;
   m_maxQuoteDist=maxDist;
   m_baseVolume=volume;
   m_maxPosition=maxPos;
   m_inventoryTarget=inventoryTarget;
   m_inventorySkewFactor=MM_Math::Clamp(skewFactor,0.0,1.0);
   m_refreshInterval=refreshSec;
   m_volatilityAdjust=volAdjust;
   m_stopLossPts=slPts;
   m_takeProfitPts=tpPts;
   m_quoteMaxAgeSec=quoteMaxAgeSec;
  }
//+------------------------------------------------------------------+
//| Set quoting mode (A-Book / B-Book)                               |
//+------------------------------------------------------------------+
void MM_MarketMakingStrategy::SetQuoteMode(const ENUM_QUOTE_MODE mode)
  {
   m_quoteMode=mode;
   if(g_LogLevel>=LOG_LEVEL_NORMAL)
      Print("[MM][CFG] QuoteMode set to "+(mode==QUOTE_MODE_ABOOK ? "A-BOOK" : "B-BOOK")+
            " for "+m_symbol);
  }
//+------------------------------------------------------------------+
//| Set quote imbalance detection parameters                         |
//+------------------------------------------------------------------+
void MM_MarketMakingStrategy::SetImbalanceParams(const bool enabled,const int windowTicks,const double threshold)
  {
   m_quoteImbalance.SetEnabled(enabled);
   m_quoteImbalance.Configure(windowTicks,threshold);

   if(g_LogLevel>=LOG_LEVEL_NORMAL)
      Print("[MM][CFG] QuoteImbalance enabled="+(enabled?"true":"false")+
            " window="+(string)windowTicks+" threshold="+DoubleToString(threshold,2));
  }
//+------------------------------------------------------------------+
//| Deinitialize                                                     |
//+------------------------------------------------------------------+
void MM_MarketMakingStrategy::Deinit(void)
  {
  }
//+------------------------------------------------------------------+
//| CORE ALGORITHM: Calculate desired bid and ask prices             |
//+------------------------------------------------------------------+
void MM_MarketMakingStrategy::CalculateQuotes(const int symbolIdx)
  {
   if(m_priceManager==NULL)
      return;

   //--- 1. Get fair price
   double fairPrice=m_priceManager.CalculateFairPrice(m_fairPriceType);
   if(fairPrice<=0.0)
      return;

   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG] MMStrategy.CalculateQuotes("+m_symbol+") Step1: fairPrice="+DoubleToString(fairPrice,m_digits)+" type="+EnumToString(m_fairPriceType));

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("MMStrategy.CalcQuotes("+m_symbol+") S1 fair="+DoubleToString(fairPrice,m_digits)+
            " bid="+DoubleToString(m_priceManager.Bid(),m_digits)+
            " ask="+DoubleToString(m_priceManager.Ask(),m_digits)+
            " last="+DoubleToString(m_priceManager.Last(),m_digits));

   //--- Feed imbalance detector with current bid/ask tick
   m_quoteImbalance.OnTick(m_priceManager.Bid(),m_priceManager.Ask());

   //--- 2. Get current spread
   double currentSpread=m_priceManager.Spread();
   if(currentSpread<=0.0)
      currentSpread=10.0;

   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG] MMStrategy.CalculateQuotes("+m_symbol+") Step2: currentSpread="+DoubleToString(currentSpread,1)+"pts");

   //--- 3. Calculate volatility multiplier
   double volMultiplier=1.0;
   if(m_volatilityAdjust)
      volMultiplier=m_priceManager.GetVolMultiplier();

   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG] MMStrategy.CalculateQuotes("+m_symbol+") Step3: volMultiplier="+DoubleToString(volMultiplier,2)+" (volAdjust="+(m_volatilityAdjust?"ON":"OFF")+")");

   //--- 4. Calculate quote spread
   double rawQuoteSpread=currentSpread*m_spreadMultiplier*volMultiplier;
   double quoteSpread=CalculateQuoteSpread(currentSpread,volMultiplier);

   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG] MMStrategy.CalculateQuotes("+m_symbol+") Step4: quoteSpread="+DoubleToString(quoteSpread,1)+"pts (mult="+DoubleToString(m_spreadMultiplier,1)+" clamped ["+DoubleToString(m_minQuoteDist,1)+","+DoubleToString(m_maxQuoteDist,1)+"])");

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("MMStrategy.CalcQuotes("+m_symbol+") S2-4 spread="+DoubleToString(currentSpread,1)+
            "pts volMult="+DoubleToString(volMultiplier,2)+
            " rawQS="+DoubleToString(rawQuoteSpread,1)+
            " clampedQS="+DoubleToString(quoteSpread,1));

   //--- 5. Calculate base bid and ask prices
   double halfSpread=quoteSpread*m_point*0.5;
   double baseBid=fairPrice-halfSpread;
   double baseAsk=fairPrice+halfSpread;

   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG] MMStrategy.CalculateQuotes("+m_symbol+") Step5: halfSpread="+DoubleToString(halfSpread,m_digits)+" baseBid="+DoubleToString(baseBid,m_digits)+" baseAsk="+DoubleToString(baseAsk,m_digits));

   //--- 6. Apply inventory skew
   double bidPrice=ApplyInventorySkew(baseBid,true);
   double askPrice=ApplyInventorySkew(baseAsk,false);

   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
     {
      double netPos=(m_orderManager!=NULL ? m_orderManager.GetNetPosition(m_symbol) : 0.0);
      Print("[MM][DEBUG] MMStrategy.CalculateQuotes("+m_symbol+") Step6: afterSkew bid="+DoubleToString(bidPrice,m_digits)+" ask="+DoubleToString(askPrice,m_digits)+" netPos="+DoubleToString(netPos,2));
     }

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("MMStrategy.CalcQuotes("+m_symbol+") S5-6 halfSpread="+DoubleToString(halfSpread,m_digits)+
            " baseBid="+DoubleToString(baseBid,m_digits)+" baseAsk="+DoubleToString(baseAsk,m_digits)+
            " bidAfterSkew="+DoubleToString(bidPrice,m_digits)+" askAfterSkew="+DoubleToString(askPrice,m_digits));

   //--- 7. Apply imbalance bias (if enabled and significant)
   ApplyImbalanceBias(bidPrice,askPrice);

   //--- 8. Round to valid price levels
   m_desiredBidPrice=MM_Math::NormalizePrice(bidPrice,m_priceManager.TickSize(),m_digits);
   m_desiredAskPrice=MM_Math::NormalizePrice(askPrice,m_priceManager.TickSize(),m_digits);

   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG] MMStrategy.CalculateQuotes("+m_symbol+") Step7: normalized bid="+DoubleToString(m_desiredBidPrice,m_digits)+" ask="+DoubleToString(m_desiredAskPrice,m_digits));

   //--- 8. Validate: ensure bid < ask and within distance constraints
   double minDistance=m_minQuoteDist*m_point;
   double maxDistance=m_maxQuoteDist*m_point;

   //--- Ensure minimum distance between bid and ask
   if(m_desiredAskPrice-m_desiredBidPrice<minDistance)
     {
      double mid=(m_desiredBidPrice+m_desiredAskPrice)/2.0;
      m_desiredBidPrice=mid-minDistance*0.5;
      m_desiredAskPrice=mid+minDistance*0.5;
     }

   //--- Clamp to max distance
   if(m_desiredAskPrice-m_desiredBidPrice>maxDistance)
     {
      double mid=(m_desiredBidPrice+m_desiredAskPrice)/2.0;
      m_desiredBidPrice=mid-maxDistance*0.5;
      m_desiredAskPrice=mid+maxDistance*0.5;
     }

   //--- 9. Apply quoting mode rules
   double bid=m_priceManager.Bid();
   double ask=m_priceManager.Ask();

   if(m_quoteMode==QUOTE_MODE_BBOOK)
     {
      //--- B-Book: quotes MUST be outside the market spread
      //    Buy limit ≤ market Bid, Sell limit ≥ market Ask

      //--- Respect broker stops level for pending order distance from market
      int stopsLevel=(int)SymbolInfoInteger(m_symbol,SYMBOL_TRADE_STOPS_LEVEL);
      double bbookMinDist=minDistance;
      if(stopsLevel>0)
        {
         double stopsDist=stopsLevel*m_point;
         if(stopsDist>bbookMinDist)
           {
            bbookMinDist=stopsDist;
            if(g_LogLevel>=LOG_LEVEL_VERBOSE)
               Print("[MM][DEBUG] B-Book: adjusted minDist from "+DoubleToString(minDistance,m_digits)+
                     " to "+DoubleToString(bbookMinDist,m_digits)+" (stopsLevel="+IntegerToString(stopsLevel)+"pts)");
           }
        }

      if(m_desiredBidPrice>=ask)
         m_desiredBidPrice=ask-bbookMinDist;
      if(m_desiredAskPrice<=bid)
         m_desiredAskPrice=bid+bbookMinDist;

      //--- Ensure buy limit is not above market bid (inside spread)
      if(m_desiredBidPrice>bid)
        {
         Print("[MM][DEBUG] B-Book: buy limit inside spread, adjusting bid="+
               DoubleToString(bid,m_digits)+" limit="+DoubleToString(m_desiredBidPrice,m_digits));
         m_desiredBidPrice=bid-bbookMinDist;
        }
      //--- Ensure sell limit is not below market ask (inside spread)
      if(m_desiredAskPrice<ask)
        {
         Print("[MM][DEBUG] B-Book: sell limit inside spread, adjusting ask="+
               DoubleToString(ask,m_digits)+" limit="+DoubleToString(m_desiredAskPrice,m_digits));
         m_desiredAskPrice=ask+bbookMinDist;
        }

      //--- Enforce stopsLevel distance from market even when outside spread
      //    Broker rejects pending orders placed within stopsLevel of market price
      if(stopsLevel>0)
        {
         double stopsDist=stopsLevel*m_point;
         double maxBuyPrice=bid-stopsDist;
         if(m_desiredBidPrice>maxBuyPrice)
           {
            if(g_LogLevel>=LOG_LEVEL_VERBOSE)
               Print("[MM][DEBUG] B-Book: buy limit within stopsLevel, adjusting "+
                     DoubleToString(m_desiredBidPrice,m_digits)+" -> "+DoubleToString(maxBuyPrice,m_digits));
            m_desiredBidPrice=maxBuyPrice;
           }
         double minSellPrice=ask+stopsDist;
         if(m_desiredAskPrice<minSellPrice)
           {
            if(g_LogLevel>=LOG_LEVEL_VERBOSE)
               Print("[MM][DEBUG] B-Book: sell limit within stopsLevel, adjusting "+
                     DoubleToString(m_desiredAskPrice,m_digits)+" -> "+DoubleToString(minSellPrice,m_digits));
            m_desiredAskPrice=minSellPrice;
           }
        }
     }
   else
     {
      //--- A-Book: allow quotes inside market spread
      //    Only enforce basic order type rules (buy ≤ ask, sell ≥ bid)
      if(m_desiredBidPrice>=ask)
         m_desiredBidPrice=ask-minDistance;
      if(m_desiredAskPrice<=bid)
         m_desiredAskPrice=bid+minDistance;

      if(g_LogLevel>=LOG_LEVEL_VERBOSE)
        {
         if(m_desiredBidPrice>bid)
            Print("[MM][DEBUG] A-Book: buy limit inside spread bid="+
                  DoubleToString(bid,m_digits)+" limit="+DoubleToString(m_desiredBidPrice,m_digits));
         if(m_desiredAskPrice<ask)
            Print("[MM][DEBUG] A-Book: sell limit inside spread ask="+
                  DoubleToString(ask,m_digits)+" limit="+DoubleToString(m_desiredAskPrice,m_digits));
        }
     }

   m_desiredBidPrice=MM_Math::NormalizePrice(m_desiredBidPrice,m_priceManager.TickSize(),m_digits);
   m_desiredAskPrice=MM_Math::NormalizePrice(m_desiredAskPrice,m_priceManager.TickSize(),m_digits);

   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG] MMStrategy.CalculateQuotes("+m_symbol+") Step8-9: FINAL bid="+DoubleToString(m_desiredBidPrice,m_digits)+" ask="+DoubleToString(m_desiredAskPrice,m_digits)+" minDist="+DoubleToString(minDistance,m_digits)+" maxDist="+DoubleToString(maxDistance,m_digits));

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("MMStrategy.CalcQuotes("+m_symbol+") S7-9 normBid="+DoubleToString(m_desiredBidPrice,m_digits)+
            " normAsk="+DoubleToString(m_desiredAskPrice,m_digits)+
            " clampDist["+DoubleToString(minDistance,m_digits)+","+DoubleToString(maxDistance,m_digits)+"]");

   //--- 10. Consolidated debug summary
   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
     {
      double atr=(m_priceManager!=NULL ? m_priceManager.ATR() : 0.0);
      Print("[MM][DEBUG] QUOTE_SUMMARY("+m_symbol+") fair="+DoubleToString(fairPrice,m_digits)+
            " spread="+DoubleToString(currentSpread,1)+"pts"+
            " volMult="+DoubleToString(volMultiplier,2)+
            " ATR="+DoubleToString(atr,m_digits)+
            " quoteSpread="+DoubleToString(quoteSpread,1)+"pts"+
            " bid="+DoubleToString(m_desiredBidPrice,m_digits)+
            " ask="+DoubleToString(m_desiredAskPrice,m_digits));
     }

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("MMStrategy.CalcQuotes("+m_symbol+") FINAL bid="+DoubleToString(m_desiredBidPrice,m_digits)+
            " ask="+DoubleToString(m_desiredAskPrice,m_digits));
  }
//+------------------------------------------------------------------+
//| Calculate quote spread based on current spread and volatility    |
//+------------------------------------------------------------------+
double MM_MarketMakingStrategy::CalculateQuoteSpread(const double currentSpread,
                                                     const double volMultiplier)
  {
   //--- Base quote spread = current spread * multiplier
   double spread=currentSpread*m_spreadMultiplier*volMultiplier;

   //--- Clamp to min/max distance
   return(MM_Math::Clamp(spread,m_minQuoteDist,m_maxQuoteDist));
  }
//+------------------------------------------------------------------+
//| Apply inventory skew adjustment to a quote price                 |
//+------------------------------------------------------------------+
double MM_MarketMakingStrategy::ApplyInventorySkew(const double basePrice,const bool isBuy)
  {
   if(m_priceManager==NULL || m_maxPosition<=0.0 || m_inventorySkewFactor<=0.0)
      return(basePrice);

   //--- Get net position
   double netPos=0.0;
   if(m_orderManager!=NULL)
      netPos=m_orderManager.GetNetPosition(m_symbol);

   //--- Calculate skew ratio [-1.0, 1.0]
   double skew=MM_Math::Clamp(netPos/m_maxPosition,-1.0,1.0);

   //--- Calculate adjustment in price units
   double currentSpread=m_priceManager.Spread();
   double adjustment=skew*m_inventorySkewFactor*currentSpread*m_point;

   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG] MMStrategy.ApplyInventorySkew("+m_symbol+") netPos="+DoubleToString(netPos,2)+" skew="+DoubleToString(skew,4)+" adj="+DoubleToString(adjustment,m_digits)+" isBuy="+(isBuy?"TRUE":"FALSE"));

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("MMStrategy.ApplySkew("+m_symbol+") netPos="+DoubleToString(netPos,2)+
            " maxPos="+DoubleToString(m_maxPosition,2)+
            " skew="+DoubleToString(skew,4)+
            " spread="+DoubleToString(currentSpread,1)+"pts"+
            " skewFactor="+DoubleToString(m_inventorySkewFactor,2)+
            " adj="+DoubleToString(adjustment,m_digits)+" isBuy="+(isBuy?"1":"0"));

   //--- Both sides push price in the same direction:
   //    Positive skew (net long):  push price DOWN → less aggressive buy, more aggressive sell
   //    Negative skew (net short): push price UP   → more aggressive buy, less aggressive sell
   return(basePrice-adjustment);
  }
//+------------------------------------------------------------------+
//| Apply imbalance bias to the bid/ask prices                       |
//| Bullish (imbalance > threshold): push ask higher, keep bid       |
//| Bearish (imbalance < -threshold): push bid lower, keep ask       |
//+------------------------------------------------------------------+
void MM_MarketMakingStrategy::ApplyImbalanceBias(double &bidPrice,double &askPrice)
  {
   if(!m_quoteImbalance.IsEnabled() || !m_quoteImbalance.IsSignificant())
      return;

   double imbalance=m_quoteImbalance.GetImbalance();
   double currentSpread=m_priceManager.Spread();
   double imbaAmount=MathAbs(imbalance)*currentSpread*m_point*0.5;

   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG] MMStrategy.ApplyImbalanceBias("+m_symbol+") imbalance="+DoubleToString(imbalance,3)+
            " amount="+DoubleToString(imbaAmount,m_digits)+
            " pre_bid="+DoubleToString(bidPrice,m_digits)+
            " pre_ask="+DoubleToString(askPrice,m_digits));

   if(imbalance>0.0)
     {
      //--- Bullish: more bid changes -> upward pressure
      //--- Push ask higher (less aggressive sell), bid unchanged (aggressive buy)
      askPrice+=imbaAmount;
      if(g_LogLevel>=LOG_LEVEL_VERBOSE)
         Print("[MM][DEBUG] MMStrategy.ApplyImbalanceBias("+m_symbol+") BULLISH: ask+= "+DoubleToString(imbaAmount,m_digits));
     }
   else
     {
      //--- Bearish: more ask changes -> downward pressure
      //--- Push bid lower (less aggressive buy), ask unchanged (aggressive sell)
      bidPrice-=imbaAmount;
      if(g_LogLevel>=LOG_LEVEL_VERBOSE)
         Print("[MM][DEBUG] MMStrategy.ApplyImbalanceBias("+m_symbol+") BEARISH: bid-= "+DoubleToString(imbaAmount,m_digits));
     }

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("MMStrategy.ImbalanceBias("+m_symbol+") imb="+DoubleToString(imbalance,3)+
            " sig="+(m_quoteImbalance.IsSignificant()?"1":"0")+
            " adj="+DoubleToString(imbaAmount,m_digits)+
            " postBid="+DoubleToString(bidPrice,m_digits)+
            " postAsk="+DoubleToString(askPrice,m_digits));
  }
//+------------------------------------------------------------------+
//| Refresh orders: sync terminal state and place/modify/cancel      |
//+------------------------------------------------------------------+
void MM_MarketMakingStrategy::RefreshOrders(const int symbolIdx)
  {
   if(m_priceManager==NULL || m_orderManager==NULL || m_riskManager==NULL)
      return;

   //--- Sync terminal state first
   m_orderManager.SyncWithTerminal();

   //--- Check if refresh is due
   if(!IsRefreshDue())
      return;

   //--- Check execution mode
   if(g_ExecutionMode==EXECUTION_MODE_PRICE_TRIGGER)
     {
      //=== v2 mode: Price-triggered execution ===
      //--- No limit orders placed; set triggers that executor monitors

      if(m_priceTriggerExecutor==NULL)
        {
         Print("[MM][ERROR] MMStrategy.RefreshOrders("+m_symbol+") PriceTriggerExecutor is NULL");
         m_lastRefreshTime=TimeCurrent();
         return;
        }

      //--- Cancel old triggers for this symbol (they will be refreshed)
      m_priceTriggerExecutor.CancelTriggers(m_symbol);

      double netPos=m_orderManager.GetNetPosition(m_symbol);

      if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
         g_logger.Trace("MMStrategy.RefreshOrders_v2("+m_symbol+") bid="+
               DoubleToString(m_desiredBidPrice,m_digits)+
               " ask="+DoubleToString(m_desiredAskPrice,m_digits)+
               " netPos="+DoubleToString(netPos,2));

      if(netPos<0.0)
        {
         //--- Net short: close short first, then open buy (先平再开)
         ulong shortTicket=m_orderManager.GetSellPositionTicket(m_symbol);
         if(shortTicket>0)
           {
            //--- isBuy=true, isClose=true: close short when Ask <= m_desiredBidPrice
            //--- then open buy at m_desiredBidPrice
            m_priceTriggerExecutor.SetCloseThenOpen(m_symbol,m_desiredBidPrice,
                                                     shortTicket,
                                                     m_desiredBidPrice,
                                                     m_baseVolume,true);
            Print("[MM][PTE] "+m_symbol+" netShort="+DoubleToString(netPos,2)+
                  " -> CloseShort+"+DoubleToString(m_baseVolume,2)+" at "+
                  DoubleToString(m_desiredBidPrice,m_digits));
           }
        }
      else if(netPos>0.0)
        {
         //--- Net long: close long first, then open sell (先平再开)
         ulong longTicket=m_orderManager.GetBuyPositionTicket(m_symbol);
         if(longTicket>0)
           {
            //--- isBuy=false, isClose=true: close long when Bid >= m_desiredAskPrice
            //--- then open sell at m_desiredAskPrice
            m_priceTriggerExecutor.SetCloseThenOpen(m_symbol,m_desiredAskPrice,
                                                     longTicket,
                                                     m_desiredAskPrice,
                                                     m_baseVolume,false);
            Print("[MM][PTE] "+m_symbol+" netLong="+DoubleToString(netPos,2)+
                  " -> CloseLong+"+DoubleToString(m_baseVolume,2)+" at "+
                  DoubleToString(m_desiredAskPrice,m_digits));
           }
        }
      else
        {
         //--- Flat: set both buy and sell open triggers (bilateral)
         m_priceTriggerExecutor.SetTrigger(m_symbol,m_desiredBidPrice,
                                           m_baseVolume,true,false,0);
         m_priceTriggerExecutor.SetTrigger(m_symbol,m_desiredAskPrice,
                                           m_baseVolume,false,false,0);
         Print("[MM][PTE] "+m_symbol+" flat -> OPEN bid="+
               DoubleToString(m_desiredBidPrice,m_digits)+" ask="+
               DoubleToString(m_desiredAskPrice,m_digits)+" vol="+
               DoubleToString(m_baseVolume,2));
        }

      m_lastRefreshTime=TimeCurrent();
      return;
     }

   //=== v1 mode: Traditional limit order placement ===
   //--- Cancel outdated base orders (TTL + price/volume check)
   CancelOutdatedBaseOrders();

   //--- Calculate SL/TP
   double slBuy=CalculateSL(true,m_desiredBidPrice);
   double tpBuy=CalculateTP(true,m_desiredAskPrice);
   double slSell=CalculateSL(false,m_desiredAskPrice);
   double tpSell=CalculateTP(false,m_desiredBidPrice);

   //--- Check remaining pending orders
   int buyCount=m_orderManager.TotalBuyOrders(m_symbol);
   int sellCount=m_orderManager.TotalSellOrders(m_symbol);

   //--- Position-aware quoting (B-Book safety): with a position, only place the closing side
   double netPos=m_orderManager.GetNetPosition(m_symbol);
   bool canPlaceBuy=(netPos<=0.0);    // Flat or short → allow buy limits
   bool canPlaceSell=(netPos>=0.0);   // Flat or long → allow sell limits

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("MMStrategy.RefreshOrders("+m_symbol+") bid="+DoubleToString(m_desiredBidPrice,m_digits)+
            " ask="+DoubleToString(m_desiredAskPrice,m_digits)+
            " buyCount="+(string)buyCount+" sellCount="+(string)sellCount+
            " netPos="+DoubleToString(netPos,2)+
            " canBuy="+(canPlaceBuy?"1":"0")+" canSell="+(canPlaceSell?"1":"0"));

   if(buyCount==0)
     {
      if(canPlaceBuy)
        {
         //--- Place new buy limit
         if(m_riskManager.CanPlaceOrder(m_symbol,m_baseVolume))
           {
            ulong ticket=m_orderManager.PlaceBuyLimit(m_symbol,m_desiredBidPrice,
                                                       m_baseVolume,slBuy,tpBuy,
                                                       "BASE_BUY");
            if(ticket>0)
               Print("[MM][ORDER] Placed Buy Limit #"+(string)ticket+
                     " "+m_symbol+" at "+DoubleToString(m_desiredBidPrice,m_digits)+
                     " vol="+DoubleToString(m_baseVolume,2));
           }
        }
      else
        {
         if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
            g_logger.Trace("MMStrategy.RefreshOrders("+m_symbol+") SKIP buy: netPos="+
                  DoubleToString(netPos,2)+" > 0 (wait for close)");
        }
     }

   //--- Check and place sell limit order (base level)
   if(sellCount==0)
     {
      if(canPlaceSell)
        {
         if(m_riskManager.CanPlaceOrder(m_symbol,m_baseVolume))
           {
            ulong ticket=m_orderManager.PlaceSellLimit(m_symbol,m_desiredAskPrice,
                                                        m_baseVolume,slSell,tpSell,
                                                        "BASE_SELL");
            if(ticket>0)
               Print("[MM][ORDER] Placed Sell Limit #"+(string)ticket+
                     " "+m_symbol+" at "+DoubleToString(m_desiredAskPrice,m_digits)+
                     " vol="+DoubleToString(m_baseVolume,2));
           }
        }
      else
        {
         if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
            g_logger.Trace("MMStrategy.RefreshOrders("+m_symbol+") SKIP sell: netPos="+
                  DoubleToString(netPos,2)+" < 0 (wait for close)");
        }
     }

   m_lastRefreshTime=TimeCurrent();
  }
//+------------------------------------------------------------------+
//| Handle a detected order fill                                     |
//+------------------------------------------------------------------+
void MM_MarketMakingStrategy::OnOrderFilled(const ulong ticket,const string symbol,
                                            const bool isBuy,const double volume)
  {
   if(symbol!=m_symbol)
      return;

   Print("[MM][FILL] Order #"+(string)ticket+" "+symbol+
         " "+(isBuy ? "BUY" : "SELL")+
         " vol="+DoubleToString(volume,2));

   //--- Immediately re-calculate quotes and refresh orders
   if(m_priceManager!=NULL)
     {
      m_priceManager.Update();
      CalculateQuotes(0);
      RefreshOrders(0);
     }
  }
//+------------------------------------------------------------------+
//| Check if enough time has passed since last refresh               |
//+------------------------------------------------------------------+
bool MM_MarketMakingStrategy::IsRefreshDue(void)
  {
   if(m_refreshInterval<=0)
      return(true);
   return(TimeCurrent()-m_lastRefreshTime>=m_refreshInterval);
  }
//+------------------------------------------------------------------+
//| Calculate stop loss price                                        |
//+------------------------------------------------------------------+
double MM_MarketMakingStrategy::CalculateSL(const bool isBuy,const double price)
  {
   if(m_stopLossPts<=0.0 || m_point<=0.0)
      return(0.0);
   double slDist=m_stopLossPts*m_point;
   if(isBuy)
      return(MM_Math::NormalizePrice(price-slDist,m_priceManager.TickSize(),m_digits));
   else
      return(MM_Math::NormalizePrice(price+slDist,m_priceManager.TickSize(),m_digits));
  }
//+------------------------------------------------------------------+
//| Calculate take profit price                                       |
//+------------------------------------------------------------------+
double MM_MarketMakingStrategy::CalculateTP(const bool isBuy,const double price)
  {
   if(m_takeProfitPts<=0.0 || m_point<=0.0)
      return(0.0);
   double tpDist=m_takeProfitPts*m_point;
   if(isBuy)
      return(MM_Math::NormalizePrice(price+tpDist,m_priceManager.TickSize(),m_digits));
   else
      return(MM_Math::NormalizePrice(price-tpDist,m_priceManager.TickSize(),m_digits));
  }
//+------------------------------------------------------------------+
//| Cancel base orders whose price or volume no longer matches       |
//+------------------------------------------------------------------+
void MM_MarketMakingStrategy::CancelOutdatedBaseOrders(void)
  {
   if(m_orderManager==NULL)
      return;

   string prefix=MM_PREFIX;

   for(int i=m_orderManager.GetTrackedCount()-1; i>=0; i--)
     {
      MMLimitOrder ord=m_orderManager.GetTrackedOrder(i);
      if(ord.symbol!=m_symbol || ord.status!=ORDER_STS_PENDING)
         continue;

      //--- TTL guard: keep order if not yet aged past the minimum lifetime
      if(m_quoteMaxAgeSec>0 && TimeCurrent()-ord.placedTime<m_quoteMaxAgeSec)
        {
         if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
            g_logger.Trace("MMStrategy.TTL("+m_symbol+") #"+(string)ord.ticket+
                  " age="+(string)(TimeCurrent()-ord.placedTime)+"s TTL="+(string)m_quoteMaxAgeSec+"s -> HOLD");
         continue;
        }

      //--- Check BASE_BUY price/volume
      if(ord.comment==prefix+"BASE_BUY")
        {
         double priceDiff=MathAbs(ord.price-m_desiredBidPrice);
         double volDiff=MathAbs(ord.volume-m_baseVolume);
         if(priceDiff>m_point*0.5 || volDiff>0.0001)
           {
            if(m_orderManager.CancelOrder(ord.ticket))
               Print("[MM][ORDER] Cancelled outdated BASE_BUY #"+(string)ord.ticket+
                     " price="+DoubleToString(ord.price,m_digits)+
                     "->"+DoubleToString(m_desiredBidPrice,m_digits));
           }
        }
      //--- Check BASE_SELL price/volume
      else if(ord.comment==prefix+"BASE_SELL")
        {
         double priceDiff=MathAbs(ord.price-m_desiredAskPrice);
         double volDiff=MathAbs(ord.volume-m_baseVolume);
         if(priceDiff>m_point*0.5 || volDiff>0.0001)
           {
            if(m_orderManager.CancelOrder(ord.ticket))
               Print("[MM][ORDER] Cancelled outdated BASE_SELL #"+(string)ord.ticket+
                     " price="+DoubleToString(ord.price,m_digits)+
                     "->"+DoubleToString(m_desiredAskPrice,m_digits));
           }
        }
     }
  }
//+------------------------------------------------------------------+
