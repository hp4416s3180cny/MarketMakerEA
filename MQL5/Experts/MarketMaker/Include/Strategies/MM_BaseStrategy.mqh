//+------------------------------------------------------------------+
//|                                              MM_BaseStrategy.mqh |
//|                                        Advanced Market Making EA |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024"
#property link      ""
#property version   "1.00"
//+------------------------------------------------------------------+
//| Class MM_BaseStrategy                                            |
//| Purpose: Abstract interface for all strategy implementations     |
//+------------------------------------------------------------------+
class MM_BaseStrategy
  {
protected:
   MM_PriceManager  *m_priceManager;      // Price data
   MM_OrderManager  *m_orderManager;      // Order operations
   MM_RiskManager   *m_riskManager;       // Risk validation

public:
   void              MM_BaseStrategy(void) { m_priceManager=NULL; m_orderManager=NULL; m_riskManager=NULL; }
   virtual void      ~MM_BaseStrategy(void) {}

   //--- Set manager references
   void              SetManagers(MM_PriceManager *price,MM_OrderManager *order,MM_RiskManager *risk)
     {
      m_priceManager=price;
      m_orderManager=order;
      m_riskManager=risk;
     }

   //--- Virtual interface
   virtual void      Init(void) = NULL;
   virtual void      Deinit(void) = NULL;
   virtual void      CalculateQuotes(const int symbolIdx) = NULL;
   virtual void      RefreshOrders(const int symbolIdx) = NULL;
   virtual void      OnOrderFilled(const ulong ticket,const string symbol,
                                   const bool isBuy,const double volume) {}
   virtual void      OnOrderExpired(const ulong ticket,const string symbol) {}
  };
//+------------------------------------------------------------------+
