//+------------------------------------------------------------------+
//|                                          MM_InventoryManager.mqh |
//|                                        Advanced Market Making EA |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024"
#property link      ""
#property version   "1.00"
//+------------------------------------------------------------------+
//| Per-symbol inventory state                                       |
//+------------------------------------------------------------------+
struct InventoryState
  {
   string           symbol;            // Symbol name
   double           netPosition;       // Current net position in lots
   double           buyVolume;         // Total buy position volume
   double           sellVolume;        // Total sell position volume
   double           skew;              // [-1.0, 1.0]
   double           unrealizedPL;      // Unrealized P/L
   double           averagePrice;      // Average entry price
   int              positionCount;     // Number of open positions
  };
//+------------------------------------------------------------------+
//| Class MM_InventoryManager                                        |
//+------------------------------------------------------------------+
class MM_InventoryManager
  {
private:
   InventoryState   m_inventory[];      // Per-symbol inventory states
   int              m_symbolCount;      // Number of tracked symbols
   double           m_maxPosition;      // Max position per symbol (lots)
   bool             m_hedgeEnabled;     // Enable hedge market orders
   double           m_hedgeThreshold;   // Skew threshold for hedge activation
   MM_OrderManager *m_orderManager;     // Reference for position data

public:
   void             MM_InventoryManager(void);
   void             ~MM_InventoryManager(void);
   void             Init(const int maxSymbols,const double maxPos,
                         const bool hedgeEnabled,const double hedgeThreshold,
                         MM_OrderManager *orderMgr);
   void             Deinit(void);
   void             Update(const int idx,const string symbol);

   //--- Accessors
   double           GetNetPosition(const int idx) const;
   double           GetSkew(const int idx) const;
   bool             IsHedgeRequired(const int idx) const;
   void             GenerateHedgeSignal(const int idx,double &priceOut,
                                        double &volumeOut,bool &isBuyOut);
   InventoryState   GetState(const int idx) const;

private:
   double           CalculateSkew(const double netPos,const double maxPos) const;
  };
//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
void MM_InventoryManager::MM_InventoryManager(void)
  {
   m_symbolCount=0;
   m_maxPosition=1.0;
   m_hedgeEnabled=false;
   m_hedgeThreshold=0.7;
   m_orderManager=NULL;
   ArrayResize(m_inventory,0);
  }
//+------------------------------------------------------------------+
//| Destructor                                                       |
//+------------------------------------------------------------------+
void MM_InventoryManager::~MM_InventoryManager(void)
  {
   Deinit();
  }
//+------------------------------------------------------------------+
//| Initialize                                                       |
//+------------------------------------------------------------------+
void MM_InventoryManager::Init(const int maxSymbols,const double maxPos,
                                const bool hedgeEnabled,const double hedgeThreshold,
                                MM_OrderManager *orderMgr)
  {
   m_symbolCount=maxSymbols;
   m_maxPosition=maxPos;
   m_hedgeEnabled=hedgeEnabled;
   m_hedgeThreshold=MM_Math::Clamp(hedgeThreshold,0.0,1.0);
   m_orderManager=orderMgr;

   ArrayResize(m_inventory,m_symbolCount);
   for(int i=0; i<m_symbolCount; i++)
     {
      ZeroMemory(m_inventory[i]);
     }
  }
//+------------------------------------------------------------------+
//| Deinitialize                                                     |
//+------------------------------------------------------------------+
void MM_InventoryManager::Deinit(void)
  {
   ArrayResize(m_inventory,0);
   m_symbolCount=0;
  }
//+------------------------------------------------------------------+
//| Update inventory state for a symbol                              |
//+------------------------------------------------------------------+
void MM_InventoryManager::Update(const int idx,const string symbol)
  {
   if(idx<0 || idx>=m_symbolCount || m_orderManager==NULL)
      return;

   double buyVol=m_orderManager.GetBuyPosition(symbol);
   double sellVol=m_orderManager.GetSellPosition(symbol);
   double netPos=buyVol-sellVol;

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("InventoryManager.Update("+(string)idx+","+symbol+") RAW buyVol="+DoubleToString(buyVol,2)+
            " sellVol="+DoubleToString(sellVol,2)+" netPos="+DoubleToString(netPos,2));

   m_inventory[idx].symbol=symbol;
   m_inventory[idx].netPosition=netPos;
   m_inventory[idx].buyVolume=buyVol;
   m_inventory[idx].sellVolume=sellVol;
   m_inventory[idx].skew=CalculateSkew(netPos,m_maxPosition);

   double profit=0.0;
   if(PositionSelect(symbol))
      profit=PositionGetDouble(POSITION_PROFIT);
   m_inventory[idx].unrealizedPL=profit;

   int posCount=0;
   uint total=PositionsTotal();
   for(uint i=0; i<total; i++)
     {
      if(PositionGetSymbol(i)==symbol)
         posCount++;
     }
   m_inventory[idx].positionCount=posCount;

   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG] InventoryManager.Update("+(string)idx+","+symbol+") buyVol="+DoubleToString(buyVol,2)+" sellVol="+DoubleToString(sellVol,2)+" netPos="+DoubleToString(netPos,2)+" skew="+DoubleToString(m_inventory[idx].skew,4)+" unrealizedPL="+DoubleToString(profit,2)+" posCount="+(string)posCount);
  }
//+------------------------------------------------------------------+
//| Calculate skew ratio: netPos / maxPos, clamped to [-1.0, 1.0]   |
//+------------------------------------------------------------------+
double MM_InventoryManager::CalculateSkew(const double netPos,const double maxPos) const
  {
   if(maxPos<=0.0)
     {
      if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
         g_logger.Trace("InventoryManager.CalcSkew netPos="+DoubleToString(netPos,2)+" maxPos="+DoubleToString(maxPos,2)+" -> 0 (maxPos<=0)");
      return(0.0);
     }
   double raw=netPos/maxPos;
   double clamped=MM_Math::Clamp(raw,-1.0,1.0);
   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("InventoryManager.CalcSkew netPos="+DoubleToString(netPos,2)+" maxPos="+DoubleToString(maxPos,2)+" raw="+DoubleToString(raw,4)+" clamped="+DoubleToString(clamped,4));
   return(clamped);
  }
//+------------------------------------------------------------------+
//| Get net position for symbol by index                              |
//+------------------------------------------------------------------+
double MM_InventoryManager::GetNetPosition(const int idx) const
  {
   if(idx<0 || idx>=m_symbolCount)
      return(0.0);
   return(m_inventory[idx].netPosition);
  }
//+------------------------------------------------------------------+
//| Get skew ratio for symbol by index                               |
//+------------------------------------------------------------------+
double MM_InventoryManager::GetSkew(const int idx) const
  {
   if(idx<0 || idx>=m_symbolCount)
      return(0.0);
   return(m_inventory[idx].skew);
  }
//+------------------------------------------------------------------+
//| Check if hedge is needed based on skew threshold                 |
//+------------------------------------------------------------------+
bool MM_InventoryManager::IsHedgeRequired(const int idx) const
  {
   if(!m_hedgeEnabled || idx<0 || idx>=m_symbolCount)
      return(false);
   bool required=MathAbs(m_inventory[idx].skew)>=m_hedgeThreshold;
   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG] InventoryManager.IsHedgeRequired("+(string)idx+") skew="+DoubleToString(m_inventory[idx].skew,4)+" threshold="+DoubleToString(m_hedgeThreshold,2)+" -> "+(required?"YES":"NO"));
   return(required);
  }
//+------------------------------------------------------------------+
//| Generate hedge signal: market order to reduce skew               |
//+------------------------------------------------------------------+
void MM_InventoryManager::GenerateHedgeSignal(const int idx,
                                              double &priceOut,
                                              double &volumeOut,
                                              bool &isBuyOut)
  {
   priceOut=0.0;
   volumeOut=0.0;
   isBuyOut=false;

   if(!m_hedgeEnabled || idx<0 || idx>=m_symbolCount)
      return;

   double skew=m_inventory[idx].skew;
   if(MathAbs(skew)<m_hedgeThreshold)
      return;

   double excessSkew=(MathAbs(skew)-m_hedgeThreshold)/(1.0-m_hedgeThreshold);
   double hedgeVolume=m_inventory[idx].netPosition*excessSkew;

   if(skew>0.0)
     {
      isBuyOut=false;
      volumeOut=hedgeVolume;
     }
   else
     {
      isBuyOut=true;
      volumeOut=MathAbs(hedgeVolume);
     }

   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG] InventoryManager.GenerateHedgeSignal("+(string)idx+") skew="+DoubleToString(skew,4)+" excess="+DoubleToString(excessSkew,4)+" -> "+(isBuyOut?"BUY":"SELL")+" vol="+DoubleToString(volumeOut,2));
  }
//+------------------------------------------------------------------+
//| Get full inventory state for a symbol                            |
//+------------------------------------------------------------------+
InventoryState MM_InventoryManager::GetState(const int idx) const
  {
   InventoryState empty={};
   if(idx<0 || idx>=m_symbolCount)
      return(empty);
   return(m_inventory[idx]);
  }
//+------------------------------------------------------------------+
