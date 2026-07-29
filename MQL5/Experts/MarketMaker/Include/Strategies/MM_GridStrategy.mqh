//+------------------------------------------------------------------+
//|                                                MM_GridStrategy.mqh |
//|                                        Advanced Market Making EA |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024"
#property link      ""
#property version   "1.00"
//+------------------------------------------------------------------+
//| Class MM_GridStrategy                                            |
//| Purpose: Layered grid orders at increasing distances from market |
//+------------------------------------------------------------------+
class MM_GridStrategy : public MM_BaseStrategy
  {
private:
   bool              m_enabled;           // Grid feature enabled
   int               m_maxLevels;         // Max grid levels per side
   double            m_gridSpacing;       // Spacing between levels (points)
   double            m_volumeMultiplier;  // Volume multiplier per level
   double            m_baseVolume;        // Base volume for level 1
   int               m_quoteMaxAgeSec;    // Max order age before cancel (seconds, 0=off)
   string            m_symbol;            // Trading symbol

   //--- Grid order metadata: per level, stores the desired price
   double            m_gridBidPrices[];   // [level] desired bid prices
   double            m_gridAskPrices[];   // [level] desired ask prices

public:
   void              MM_GridStrategy(void);
   void              ~MM_GridStrategy(void);
   void              Init(void) override;
   void              Deinit(void) override;
   void              SetParams(const bool enabled,const int maxLevels,
                               const double spacing,const double volMult,
                               const double baseVol,const int quoteMaxAgeSec=0);
   void              CalculateQuotes(const int symbolIdx) override;
   void              RefreshOrders(const int symbolIdx) override;
   void              OnOrderFilled(const ulong ticket,const string symbol,
                                   const bool isBuy,const double volume) override;

private:
   double            CalculateGridPrice(const double basePrice,const bool isBuy,const int level);
   double            CalculateGridVolume(const int level);
   string            MakeComment(const bool isBuy,const int level);
   void              CancelOutdatedGridOrders(void);
  };
//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
void MM_GridStrategy::MM_GridStrategy(void)
  {
   m_enabled=false;
   m_maxLevels=3;
   m_gridSpacing=50.0;
   m_volumeMultiplier=1.5;
   m_baseVolume=0.01;
   m_quoteMaxAgeSec=0;
   ArrayResize(m_gridBidPrices,0);
   ArrayResize(m_gridAskPrices,0);
  }
//+------------------------------------------------------------------+
//| Destructor                                                       |
//+------------------------------------------------------------------+
void MM_GridStrategy::~MM_GridStrategy(void)
  {
   Deinit();
  }
//+------------------------------------------------------------------+
//| Initialize                                                       |
//+------------------------------------------------------------------+
void MM_GridStrategy::Init(void)
  {
   if(m_priceManager==NULL)
      return;
   m_symbol=m_priceManager.Name();
   Print("[MM][GRID] Grid strategy initialized for "+m_symbol+
         " levels="+(string)m_maxLevels+" spacing="+DoubleToString(m_gridSpacing,1));
  }
//+------------------------------------------------------------------+
//| Set grid parameters                                              |
//+------------------------------------------------------------------+
void MM_GridStrategy::SetParams(const bool enabled,const int maxLevels,
                                const double spacing,const double volMult,
                                const double baseVol,const int quoteMaxAgeSec=0)
  {
   m_enabled=enabled;
   m_maxLevels=MathMax(1,MathMin(maxLevels,MM_MAX_GRID_LEVELS));
   m_gridSpacing=spacing;
   m_volumeMultiplier=volMult;
   m_baseVolume=baseVol;
   m_quoteMaxAgeSec=quoteMaxAgeSec;
  }
//+------------------------------------------------------------------+
//| Deinitialize                                                     |
//+------------------------------------------------------------------+
void MM_GridStrategy::Deinit(void)
  {
  }
//+------------------------------------------------------------------+
//| Calculate prices for all grid levels                             |
//+------------------------------------------------------------------+
void MM_GridStrategy::CalculateQuotes(const int symbolIdx)
  {
   if(!m_enabled || m_priceManager==NULL)
      return;

   double baseBid=m_priceManager.Bid();
   double baseAsk=m_priceManager.Ask();

   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG] GridStrategy.CalculateQuotes("+m_symbol+") baseBid="+DoubleToString(baseBid,m_priceManager.Digits())+" baseAsk="+DoubleToString(baseAsk,m_priceManager.Digits())+" levels="+(string)m_maxLevels);

   ArrayResize(m_gridBidPrices,m_maxLevels);
   ArrayResize(m_gridAskPrices,m_maxLevels);

   for(int level=0; level<m_maxLevels; level++)
     {
      m_gridBidPrices[level]=CalculateGridPrice(baseBid,true,level);
      m_gridAskPrices[level]=CalculateGridPrice(baseAsk,false,level);
      if(g_LogLevel>=LOG_LEVEL_VERBOSE)
         Print("[MM][DEBUG] GridStrategy.CalculateQuotes("+m_symbol+") Level "+(string)(level+1)+": bid="+DoubleToString(m_gridBidPrices[level],m_priceManager.Digits())+" ask="+DoubleToString(m_gridAskPrices[level],m_priceManager.Digits()));
      if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
        {
         double vol=CalculateGridVolume(level);
         g_logger.Trace("GridStrategy.CalcQuotes("+m_symbol+") L"+(string)(level+1)+" spacing="+DoubleToString(m_gridSpacing,1)+
               "pts bid="+DoubleToString(m_gridBidPrices[level],m_priceManager.Digits())+
               " ask="+DoubleToString(m_gridAskPrices[level],m_priceManager.Digits())+
               " vol="+DoubleToString(vol,2));
        }
     }
  }
//+------------------------------------------------------------------+
//| Calculate price for a specific grid level                        |
//+------------------------------------------------------------------+
double MM_GridStrategy::CalculateGridPrice(const double basePrice,const bool isBuy,const int level)
  {
   if(m_priceManager==NULL)
      return(basePrice);

   double spacing=m_gridSpacing*m_priceManager.Point();
   int levelOffset=level+1; // level 0 = first grid tier

   if(isBuy)
     {
      //--- Buy grid: progressively lower prices
      return(basePrice-levelOffset*spacing);
     }
   else
     {
      //--- Sell grid: progressively higher prices
      return(basePrice+levelOffset*spacing);
     }
  }
//+------------------------------------------------------------------+
//| Calculate volume for a grid level (geometric progression)        |
//+------------------------------------------------------------------+
double MM_GridStrategy::CalculateGridVolume(const int level)
  {
   return(m_baseVolume*MathPow(m_volumeMultiplier,level));
  }
//+------------------------------------------------------------------+
//| Refresh grid orders                                              |
//+------------------------------------------------------------------+
void MM_GridStrategy::RefreshOrders(const int symbolIdx)
  {
   if(!m_enabled || m_orderManager==NULL || m_riskManager==NULL)
      return;

   //--- Cancel outdated grid orders whose price has changed
   CancelOutdatedGridOrders();

   //--- Position-aware quoting: with a position, only place the closing side
   double netPos=(m_orderManager!=NULL) ? m_orderManager.GetNetPosition(m_symbol) : 0.0;
   bool canPlaceBuy=(netPos<=0.0);
   bool canPlaceSell=(netPos>=0.0);

   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG] GridStrategy.RefreshOrders("+m_symbol+") netPos="+DoubleToString(netPos,2)+
            " canBuy="+(canPlaceBuy?"1":"0")+" canSell="+(canPlaceSell?"1":"0"));

   for(int level=0; level<m_maxLevels; level++)
     {
      string buyComment=MakeComment(true,level);
      string sellComment=MakeComment(false,level);

      double volume=CalculateGridVolume(level);

      //--- Check if buy order at this level exists
      bool buyExists=false;
      for(int i=0; i<m_orderManager.GetTrackedCount(); i++)
        {
         MMLimitOrder ord=m_orderManager.GetTrackedOrder(i);
         if(ord.symbol==m_symbol && ord.comment==buyComment && ord.status==ORDER_STS_PENDING)
           {
            buyExists=true;
            break;
           }
        }

      //--- Check if sell order at this level exists
      bool sellExists=false;
      for(int i=0; i<m_orderManager.GetTrackedCount(); i++)
        {
         MMLimitOrder ord=m_orderManager.GetTrackedOrder(i);
         if(ord.symbol==m_symbol && ord.comment==sellComment && ord.status==ORDER_STS_PENDING)
           {
            sellExists=true;
            break;
           }
        }

      if(g_LogLevel>=LOG_LEVEL_VERBOSE)
         Print("[MM][DEBUG] GridStrategy.RefreshOrders("+m_symbol+") Level "+(string)(level+1)+" vol="+DoubleToString(volume,2)+" buyExists="+(buyExists?"YES":"NO")+" sellExists="+(sellExists?"YES":"NO"));

      if(!buyExists && m_gridBidPrices[level]>0.0 && canPlaceBuy)
        {
         if(m_riskManager.CanPlaceOrder(m_symbol,volume))
           {
            ulong ticket=m_orderManager.PlaceBuyLimit(m_symbol,m_gridBidPrices[level],
                                                       volume,0.0,0.0,buyComment);
            if(ticket>0)
               Print("[MM][GRID] Buy level "+(string)(level+1)+" #"+(string)ticket+
                     " at "+DoubleToString(m_gridBidPrices[level],m_priceManager.Digits()));
           }
        }

      if(!sellExists && m_gridAskPrices[level]>0.0 && canPlaceSell)
        {
         if(m_riskManager.CanPlaceOrder(m_symbol,volume))
           {
            ulong ticket=m_orderManager.PlaceSellLimit(m_symbol,m_gridAskPrices[level],
                                                        volume,0.0,0.0,sellComment);
            if(ticket>0)
               Print("[MM][GRID] Sell level "+(string)(level+1)+" #"+(string)ticket+
                     " at "+DoubleToString(m_gridAskPrices[level],m_priceManager.Digits()));
           }
        }
     }
  }
//+------------------------------------------------------------------+
//| Handle grid order fill                                           |
//+------------------------------------------------------------------+
void MM_GridStrategy::OnOrderFilled(const ulong ticket,const string symbol,
                                    const bool isBuy,const double volume)
  {
   if(!m_enabled || symbol!=m_symbol)
      return;

   if(m_priceManager!=NULL)
     {
      m_priceManager.Update();
      CalculateQuotes(0);
      RefreshOrders(0);
     }
  }
//+------------------------------------------------------------------+
//| Generate order comment for grid level                            |
//+------------------------------------------------------------------+
string MM_GridStrategy::MakeComment(const bool isBuy,const int level)
  {
   return("GRID_"+(string)(level+1)+"_"+(isBuy ? "BUY" : "SELL"));
  }
//+------------------------------------------------------------------+
//| Cancel grid orders whose price no longer matches                 |
//+------------------------------------------------------------------+
void MM_GridStrategy::CancelOutdatedGridOrders(void)
  {
   if(m_orderManager==NULL || m_priceManager==NULL)
      return;

   int digits=m_priceManager.Digits();
   double point=m_priceManager.Point();
   string prefix=MM_PREFIX;

   for(int level=0; level<m_maxLevels; level++)
     {
      string buyComment=prefix+MakeComment(true,level);
      string sellComment=prefix+MakeComment(false,level);

      for(int i=m_orderManager.GetTrackedCount()-1; i>=0; i--)
        {
         MMLimitOrder ord=m_orderManager.GetTrackedOrder(i);
         if(ord.symbol!=m_symbol || ord.status!=ORDER_STS_PENDING)
            continue;

         //--- TTL guard: keep order if not yet aged past the minimum lifetime
         if(m_quoteMaxAgeSec>0 && TimeCurrent()-ord.placedTime<m_quoteMaxAgeSec)
           {
            if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
               g_logger.Trace("GridStrategy.TTL("+m_symbol+") #"+(string)ord.ticket+
                     " age="+(string)(TimeCurrent()-ord.placedTime)+"s TTL="+(string)m_quoteMaxAgeSec+"s -> HOLD");
            continue;
           }

         //--- Cancel buy if price changed
         if(ord.comment==buyComment)
           {
            double priceDiff=MathAbs(ord.price-m_gridBidPrices[level]);
            if(priceDiff>point*0.5)
              {
               if(m_orderManager.CancelOrder(ord.ticket))
                  Print("[MM][GRID] Cancelled outdated "+buyComment+
                        " #"+(string)ord.ticket+
                        " price="+DoubleToString(ord.price,digits)+
                        "->"+DoubleToString(m_gridBidPrices[level],digits));
              }
           }
         //--- Cancel sell if price changed
         else if(ord.comment==sellComment)
           {
            double priceDiff=MathAbs(ord.price-m_gridAskPrices[level]);
            if(priceDiff>point*0.5)
              {
               if(m_orderManager.CancelOrder(ord.ticket))
                  Print("[MM][GRID] Cancelled outdated "+sellComment+
                        " #"+(string)ord.ticket+
                        " price="+DoubleToString(ord.price,digits)+
                        "->"+DoubleToString(m_gridAskPrices[level],digits));
              }
           }
        }
     }
  }
//+------------------------------------------------------------------+
