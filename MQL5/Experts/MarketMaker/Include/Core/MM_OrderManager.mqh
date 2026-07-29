//+------------------------------------------------------------------+
//|                                                MM_OrderManager.mqh |
//|                                        Advanced Market Making EA |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024"
#property link      ""
#property version   "1.00"
#include <Trade\Trade.mqh>
#include <Trade\OrderInfo.mqh>
//+------------------------------------------------------------------+
//| Class MM_OrderManager                                            |
//| Purpose: CTrade wrapper with internal order tracking and sync    |
//+------------------------------------------------------------------+
class MM_OrderManager
  {
private:
   CTrade            m_trade;             // Standard library trade object
   COrderInfo        m_orderInfo;         // Order info helper
   MMLimitOrder      m_trackedOrders[];   // Internal order tracking array
   int               m_magicNumber;       // Expert magic number
   int               m_symbolCount;       // Number of active symbols
   bool              m_initialized;       // Manager ready flag

   //--- Internal helpers
   bool              IsOurOrder(const ulong ticket);
   int               FindTrackedByTicket(const ulong ticket);
   void              AddTrackedOrder(const MMLimitOrder &order);
   void              RemoveTrackedOrder(const int idx);
   void              CleanStaleTracks(void);

public:
   void              MM_OrderManager(void);
   void              ~MM_OrderManager(void);
   void              Init(const int magicNumber);
   void              Deinit(void);

   //--- Configuration
   void              SetSlippage(const int slippage) { m_trade.SetDeviationInPoints(slippage); }
   void              SetDeviation(const int deviation) { m_trade.SetDeviationInPoints(deviation); }
   void              SetTypeFilling(const ENUM_ORDER_TYPE_FILLING filling) { m_trade.SetTypeFilling(filling); }
   int               MagicNumber(void) const { return(m_magicNumber); }

   //--- Order lifecycle
   ulong             PlaceBuyLimit(const string symbol,const double price,const double volume,
                                   const double sl,const double tp,const string comment);
   ulong             PlaceSellLimit(const string symbol,const double price,const double volume,
                                    const double sl,const double tp,const string comment);
   bool              ModifyOrder(const ulong ticket,const double price,const double sl,const double tp);
   bool              CancelOrder(const ulong ticket);
   int               CancelAllOrders(const string symbol="");
   int               CancelAllByComment(const string commentPrefix);

   //--- Market order wrappers (for PriceTriggerExecutor)
   ulong             MarketBuy(const string symbol,const double volume,
                               const double sl,const double tp,const string comment);
   ulong             MarketSell(const string symbol,const double volume,
                                const double sl,const double tp,const string comment);
   bool              ClosePosition(const ulong ticket);
   ulong             GetBuyPositionTicket(const string symbol);
   ulong             GetSellPositionTicket(const string symbol);

   //--- Terminal sync
   void              SyncWithTerminal(void);
   void              SyncPositions(const string symbol);

   //--- Query
   int               TotalOpenOrders(const string symbol="") const;
   int               TotalBuyOrders(const string symbol="") const;
   int               TotalSellOrders(const string symbol="") const;
   double            TotalVolume(const string symbol="") const;
   double            GetNetPosition(const string symbol);
   double            GetBuyPosition(const string symbol);
   double            GetSellPosition(const string symbol);
   int               GetTrackedCount(void) const { return(ArraySize(m_trackedOrders)); }
   MMLimitOrder      GetTrackedOrder(const int idx) const;
  };
//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
void MM_OrderManager::MM_OrderManager(void)
  {
   m_magicNumber=0;
   m_symbolCount=0;
   m_initialized=false;
   ArrayResize(m_trackedOrders,0);
  }
//+------------------------------------------------------------------+
//| Destructor                                                       |
//+------------------------------------------------------------------+
void MM_OrderManager::~MM_OrderManager(void)
  {
   Deinit();
  }
//+------------------------------------------------------------------+
//| Initialize with magic number                                     |
//+------------------------------------------------------------------+
void MM_OrderManager::Init(const int magicNumber)
  {
   m_magicNumber=magicNumber;
   m_trade.SetExpertMagicNumber(magicNumber);
   m_initialized=true;

   //--- Initial sync
   SyncWithTerminal();
  }
//+------------------------------------------------------------------+
//| Deinitialize - cancel all orders                                 |
//+------------------------------------------------------------------+
void MM_OrderManager::Deinit(void)
  {
   if(m_initialized)
     {
      CancelAllOrders();
     }
   ArrayResize(m_trackedOrders,0);
   m_initialized=false;
  }
//+------------------------------------------------------------------+
//| Place a Buy Limit order                                          |
//+------------------------------------------------------------------+
ulong MM_OrderManager::PlaceBuyLimit(const string symbol,const double price,
                                     const double volume,const double sl,
                                     const double tp,const string comment)
  {
   if(!m_initialized)
      return(MM_INVALID_TICKET);

   string commentFull=MM_PREFIX+comment;

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("OrderManager.PlaceBuyLimit "+symbol+" price="+DoubleToString(price,6)+
            " vol="+DoubleToString(volume,2)+" sl="+DoubleToString(sl,6)+" tp="+DoubleToString(tp,6)+
            " comment="+commentFull);

   if(m_trade.BuyLimit(volume,price,symbol,sl,tp,ORDER_TIME_GTC,0,commentFull))
     {
      ulong ticket=m_trade.ResultOrder();
      if(ticket>0)
        {
         MMLimitOrder tracked;
         tracked.ticket    =ticket;
         tracked.symbol    =symbol;
         tracked.magic     =m_magicNumber;
         tracked.price     =price;
         tracked.volume    =volume;
         tracked.isBuy     =true;
         tracked.levelIndex=0;
         tracked.placedTime=TimeCurrent();
         tracked.status    =ORDER_STS_PENDING;
         tracked.comment   =commentFull;
         AddTrackedOrder(tracked);
         if(g_LogLevel>=LOG_LEVEL_VERBOSE)
            Print("[MM][DEBUG] OrderManager.PlaceBuyLimit("+symbol+") SUCCESS ticket=#"+(string)ticket+" price="+DoubleToString(price,6));
        }
      return(ticket);
     }

   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG] OrderManager.PlaceBuyLimit("+symbol+") FAILED");
   return(MM_INVALID_TICKET);
  }
//+------------------------------------------------------------------+
//| Place a Sell Limit order                                         |
//+------------------------------------------------------------------+
ulong MM_OrderManager::PlaceSellLimit(const string symbol,const double price,
                                      const double volume,const double sl,
                                      const double tp,const string comment)
  {
   if(!m_initialized)
      return(MM_INVALID_TICKET);

   string commentFull=MM_PREFIX+comment;

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("OrderManager.PlaceSellLimit "+symbol+" price="+DoubleToString(price,6)+
            " vol="+DoubleToString(volume,2)+" sl="+DoubleToString(sl,6)+" tp="+DoubleToString(tp,6)+
            " comment="+commentFull);

   if(m_trade.SellLimit(volume,price,symbol,sl,tp,ORDER_TIME_GTC,0,commentFull))
     {
      ulong ticket=m_trade.ResultOrder();
      if(ticket>0)
        {
         MMLimitOrder tracked;
         tracked.ticket    =ticket;
         tracked.symbol    =symbol;
         tracked.magic     =m_magicNumber;
         tracked.price     =price;
         tracked.volume    =volume;
         tracked.isBuy     =false;
         tracked.levelIndex=0;
         tracked.placedTime=TimeCurrent();
         tracked.status    =ORDER_STS_PENDING;
         tracked.comment   =commentFull;
         AddTrackedOrder(tracked);
         if(g_LogLevel>=LOG_LEVEL_VERBOSE)
            Print("[MM][DEBUG] OrderManager.PlaceSellLimit("+symbol+") SUCCESS ticket=#"+(string)ticket+" price="+DoubleToString(price,6));
        }
      return(ticket);
     }

   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG] OrderManager.PlaceSellLimit("+symbol+") FAILED");
   return(MM_INVALID_TICKET);
  }
//+------------------------------------------------------------------+
//| Modify an existing order                                         |
//+------------------------------------------------------------------+
bool MM_OrderManager::ModifyOrder(const ulong ticket,const double price,
                                   const double sl,const double tp)
  {
   if(!m_initialized || ticket==MM_INVALID_TICKET)
      return(false);

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("OrderManager.ModifyOrder #"+(string)ticket+" newPrice="+DoubleToString(price,6));

   return(m_trade.OrderModify(ticket,price,sl,tp,ORDER_TIME_GTC,0,0.0));
  }
//+------------------------------------------------------------------+
//| Cancel a single order                                            |
//+------------------------------------------------------------------+
bool MM_OrderManager::CancelOrder(const ulong ticket)
  {
   if(!m_initialized || ticket==MM_INVALID_TICKET)
      return(false);

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("OrderManager.CancelOrder #"+(string)ticket);

   if(m_trade.OrderDelete(ticket))
     {
      int idx=FindTrackedByTicket(ticket);
      if(idx>=0)
         RemoveTrackedOrder(idx);
      return(true);
     }
   return(false);
  }
//+------------------------------------------------------------------+
//| Cancel all orders for a symbol (or all if symbol is empty)       |
//+------------------------------------------------------------------+
int MM_OrderManager::CancelAllOrders(const string symbol="")
  {
   if(!m_initialized)
      return(0);

   int count=0;
   for(int i=ArraySize(m_trackedOrders)-1; i>=0; i--)
     {
      if(symbol=="" || m_trackedOrders[i].symbol==symbol)
        {
         if(m_trackedOrders[i].status==ORDER_STS_PENDING)
           {
            if(m_trade.OrderDelete(m_trackedOrders[i].ticket))
              {
               RemoveTrackedOrder(i);
               count++;
              }
           }
         else
           {
            RemoveTrackedOrder(i);
           }
        }
     }
   return(count);
  }
//+------------------------------------------------------------------+
//| Cancel all orders matching a comment prefix                      |
//+------------------------------------------------------------------+
int MM_OrderManager::CancelAllByComment(const string commentPrefix)
  {
   if(!m_initialized)
      return(0);

   int count=0;
   for(int i=ArraySize(m_trackedOrders)-1; i>=0; i--)
     {
      if(StringFind(m_trackedOrders[i].comment,commentPrefix)>=0)
        {
         if(m_trackedOrders[i].status==ORDER_STS_PENDING)
           {
            if(m_trade.OrderDelete(m_trackedOrders[i].ticket))
              {
               RemoveTrackedOrder(i);
               count++;
              }
           }
         else
           {
            RemoveTrackedOrder(i);
           }
        }
     }
   return(count);
  }
//+------------------------------------------------------------------+
//| Market Buy (market order open)                                   |
//+------------------------------------------------------------------+
ulong MM_OrderManager::MarketBuy(const string symbol,const double volume,
                                  const double sl,const double tp,const string comment)
  {
   if(!m_initialized)
      return(MM_INVALID_TICKET);

   string commentFull=MM_PREFIX+comment;

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("OrderManager.MarketBuy "+symbol+" vol="+DoubleToString(volume,2)+
            " sl="+DoubleToString(sl,6)+" tp="+DoubleToString(tp,6)+" comment="+commentFull);

   if(m_trade.Buy(volume,symbol,0.0,sl,tp,commentFull))
     {
      ulong ticket=m_trade.ResultOrder();
      if(ticket>0)
        {
         if(g_LogLevel>=LOG_LEVEL_VERBOSE)
            Print("[MM][DEBUG] OrderManager.MarketBuy("+symbol+") SUCCESS ticket=#"+(string)ticket);
        }
      return(ticket);
     }

   Print("[MM][ERROR] OrderManager.MarketBuy("+symbol+") FAILED retcode="+(string)m_trade.ResultRetcode());
   return(MM_INVALID_TICKET);
  }
//+------------------------------------------------------------------+
//| Market Sell (market order open)                                  |
//+------------------------------------------------------------------+
ulong MM_OrderManager::MarketSell(const string symbol,const double volume,
                                   const double sl,const double tp,const string comment)
  {
   if(!m_initialized)
      return(MM_INVALID_TICKET);

   string commentFull=MM_PREFIX+comment;

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("OrderManager.MarketSell "+symbol+" vol="+DoubleToString(volume,2)+
            " sl="+DoubleToString(sl,6)+" tp="+DoubleToString(tp,6)+" comment="+commentFull);

   if(m_trade.Sell(volume,symbol,0.0,sl,tp,commentFull))
     {
      ulong ticket=m_trade.ResultOrder();
      if(ticket>0)
        {
         if(g_LogLevel>=LOG_LEVEL_VERBOSE)
            Print("[MM][DEBUG] OrderManager.MarketSell("+symbol+") SUCCESS ticket=#"+(string)ticket);
        }
      return(ticket);
     }

   Print("[MM][ERROR] OrderManager.MarketSell("+symbol+") FAILED retcode="+(string)m_trade.ResultRetcode());
   return(MM_INVALID_TICKET);
  }
//+------------------------------------------------------------------+
//| Close a position by ticket                                       |
//+------------------------------------------------------------------+
bool MM_OrderManager::ClosePosition(const ulong ticket)
  {
   if(!m_initialized || ticket==MM_INVALID_TICKET)
      return(false);

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("OrderManager.ClosePosition #"+(string)ticket);

   if(m_trade.PositionClose(ticket))
     {
      if(g_LogLevel>=LOG_LEVEL_VERBOSE)
         Print("[MM][DEBUG] OrderManager.ClosePosition #"+(string)ticket+" SUCCESS");
      return(true);
     }

   Print("[MM][ERROR] OrderManager.ClosePosition #"+(string)ticket+" FAILED retcode="+(string)m_trade.ResultRetcode());
   return(false);
  }
//+------------------------------------------------------------------+
//| Get the first buy position ticket for a symbol                   |
//+------------------------------------------------------------------+
ulong MM_OrderManager::GetBuyPositionTicket(const string symbol)
  {
   if(!m_initialized || symbol=="")
      return(MM_INVALID_TICKET);

   uint total=PositionsTotal();
   for(uint i=0; i<total; i++)
     {
      if(PositionGetSymbol(i)!=symbol)
         continue;
      if(PositionGetInteger(POSITION_MAGIC)!=m_magicNumber)
         continue;
      if(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY)
         return(PositionGetTicket(i));
     }

   //--- Fallback: netting mode check
   if(PositionSelect(symbol))
     {
      if(PositionGetInteger(POSITION_MAGIC)==m_magicNumber &&
         PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY)
         return(PositionGetTicket(0));
     }
   return(MM_INVALID_TICKET);
  }
//+------------------------------------------------------------------+
//| Get the first sell position ticket for a symbol                  |
//+------------------------------------------------------------------+
ulong MM_OrderManager::GetSellPositionTicket(const string symbol)
  {
   if(!m_initialized || symbol=="")
      return(MM_INVALID_TICKET);

   uint total=PositionsTotal();
   for(uint i=0; i<total; i++)
     {
      if(PositionGetSymbol(i)!=symbol)
         continue;
      if(PositionGetInteger(POSITION_MAGIC)!=m_magicNumber)
         continue;
      if(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_SELL)
         return(PositionGetTicket(i));
     }

   //--- Fallback: netting mode check
   if(PositionSelect(symbol))
     {
      if(PositionGetInteger(POSITION_MAGIC)==m_magicNumber &&
         PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_SELL)
         return(PositionGetTicket(0));
     }
   return(MM_INVALID_TICKET);
  }
//+------------------------------------------------------------------+
//| Synchronize internal tracking with terminal state                |
//+------------------------------------------------------------------+
void MM_OrderManager::SyncWithTerminal(void)
  {
   if(!m_initialized)
      return;

   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG] OrderManager.SyncWithTerminal() tracked="+(string)ArraySize(m_trackedOrders)+" terminalTotal="+(string)OrdersTotal());

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("OrderManager.SyncWithTerminal START tracked="+(string)ArraySize(m_trackedOrders)+
            " terminal="+(string)OrdersTotal()+" magic="+(string)m_magicNumber);

//--- Create a set of terminal order tickets for our magic number
   bool terminalFound[];
   ArrayResize(terminalFound,ArraySize(m_trackedOrders));
   ArrayInitialize(terminalFound,false);

//--- Iterate through all open orders in terminal
   ulong terminalTickets[];
   ArrayResize(terminalTickets,0);

   int total=OrdersTotal();
   for(int i=0; i<total; i++)
     {
      if(m_orderInfo.SelectByIndex(i))
        {
         if((int)m_orderInfo.Magic()==m_magicNumber)
           {
            ulong ticket=m_orderInfo.Ticket();
            int size=ArraySize(terminalTickets);
            ArrayResize(terminalTickets,size+1);
            terminalTickets[size]=ticket;

            //--- Update or add to tracking
            int idx=FindTrackedByTicket(ticket);
            if(idx>=0)
              {
               terminalFound[idx]=true;
               m_trackedOrders[idx].price=m_orderInfo.PriceOpen();
               m_trackedOrders[idx].volume=m_orderInfo.VolumeInitial();
               m_trackedOrders[idx].status=ORDER_STS_PENDING;
              }
            else
              {
               //--- Order exists in terminal but not tracked by ticket
               //--- Try to reuse an existing non-PENDING entry for same symbol+side
               string termComment=m_orderInfo.Comment();
               bool isBuyOrder=(m_orderInfo.OrderType()==ORDER_TYPE_BUY_LIMIT ||
                                m_orderInfo.OrderType()==ORDER_TYPE_BUY_STOP);
               string termSymbol=m_orderInfo.Symbol();
               int reuseIdx=-1;
               for(int j=0; j<ArraySize(m_trackedOrders); j++)
                 {
                  if(m_trackedOrders[j].symbol==termSymbol &&
                     m_trackedOrders[j].isBuy==isBuyOrder &&
                     m_trackedOrders[j].status!=ORDER_STS_PENDING)
                    {
                     reuseIdx=j;
                     break;
                    }
                 }

               if(reuseIdx>=0)
                 {
                  //--- Reuse existing slot: update with new order info
                  m_trackedOrders[reuseIdx].ticket    =ticket;
                  m_trackedOrders[reuseIdx].price     =m_orderInfo.PriceOpen();
                  m_trackedOrders[reuseIdx].volume    =m_orderInfo.VolumeInitial();
                  m_trackedOrders[reuseIdx].placedTime=TimeCurrent();
                  m_trackedOrders[reuseIdx].status    =ORDER_STS_PENDING;
                  m_trackedOrders[reuseIdx].comment   =termComment;
                  m_trackedOrders[reuseIdx].magic     =(int)m_orderInfo.Magic();
                  if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
                     g_logger.Trace("OrderManager.SyncWithTerminal() REUSE tracked["+(string)reuseIdx+
                           "] ticket=#"+(string)ticket+" "+termSymbol+" price="+DoubleToString(m_orderInfo.PriceOpen(),6));
                 }
               else
                 {
                  //--- No reusable slot found — add new entry
                  MMLimitOrder newOrder;
                  newOrder.ticket    =ticket;
                  newOrder.symbol    =termSymbol;
                  newOrder.magic     =(int)m_orderInfo.Magic();
                  newOrder.price     =m_orderInfo.PriceOpen();
                  newOrder.volume    =m_orderInfo.VolumeInitial();
                  newOrder.isBuy     =isBuyOrder;
                  newOrder.levelIndex=0;
                  newOrder.placedTime=TimeCurrent();
                  newOrder.status    =ORDER_STS_PENDING;
                  newOrder.comment   =termComment;
                  AddTrackedOrder(newOrder);
                  if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
                     g_logger.Trace("OrderManager.SyncWithTerminal() NEW tracked["+(string)(ArraySize(m_trackedOrders)-1)+
                           "] ticket=#"+(string)ticket+" "+termSymbol+" price="+DoubleToString(m_orderInfo.PriceOpen(),6));
                 }
              }
           }
        }
     }

//--- Mark tracked orders not in terminal as filled/cancelled
   for(int i=0; i<ArraySize(m_trackedOrders); i++)
     {
      if(!terminalFound[i] && m_trackedOrders[i].status==ORDER_STS_PENDING)
        {
         //--- Order ticket no longer in pending orders. Check history for actual state.
         if(HistoryOrderSelect(m_trackedOrders[i].ticket))
           {
            ENUM_ORDER_STATE histState=(ENUM_ORDER_STATE)HistoryOrderGetInteger(m_trackedOrders[i].ticket,ORDER_STATE);
            if(histState==ORDER_STATE_FILLED)
              {
               m_trackedOrders[i].status=ORDER_STS_FILLED;
               if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
                  g_logger.Trace("OrderManager.SyncWithTerminal() ticket=#"+(string)m_trackedOrders[i].ticket+" FILLED (hist)");
              }
            else
              {
               m_trackedOrders[i].status=ORDER_STS_CANCELLED;
               if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
                  g_logger.Trace("OrderManager.SyncWithTerminal() ticket=#"+(string)m_trackedOrders[i].ticket+" CANCELLED (hist state="+(string)histState+")");
              }
           }
         else
           {
            //--- Not in history either — treat as cancelled
            m_trackedOrders[i].status=ORDER_STS_CANCELLED;
            if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
               g_logger.Trace("OrderManager.SyncWithTerminal() ticket=#"+(string)m_trackedOrders[i].ticket+" CANCELLED (no hist)");
           }
        }
     }

   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG] OrderManager.SyncWithTerminal() done — tracked orders: "+(string)ArraySize(m_trackedOrders));

//--- Clean up old cancelled/filled entries (keep last 100 max)
   CleanStaleTracks();

//--- CloseBy: if both buy and sell positions exist for same symbol, net them out
//--- This implements "先平仓,再开仓" — when a limit order fills, immediately close
//--- the opposite position rather than creating a new hedged position.
   string posSymbols[];
   ArrayResize(posSymbols,0);
   uint posTotal=PositionsTotal();
   for(uint i=0; i<posTotal; i++)
     {
      if(PositionGetInteger(POSITION_MAGIC)!=m_magicNumber)
         continue;
      string sym=PositionGetSymbol(i);
      bool found=false;
      for(int j=0; j<ArraySize(posSymbols); j++)
        {
         if(posSymbols[j]==sym) { found=true; break; }
        }
      if(!found)
        {
         int sz=ArraySize(posSymbols);
         ArrayResize(posSymbols,sz+1);
         posSymbols[sz]=sym;
        }
     }
   for(int s=0; s<ArraySize(posSymbols); s++)
      SyncPositions(posSymbols[s]);
  }
//+------------------------------------------------------------------+
//| Sync positions: if both buy and sell exist, CloseBy the pair     |
//| This implements "先平仓,再开仓" — when a limit fills and creates |
//| an opposite position, net it out against the existing position.  |
//+------------------------------------------------------------------+
void MM_OrderManager::SyncPositions(const string symbol)
  {
   if(!m_initialized || symbol=="")
      return;

   ulong buyTicket=0;
   ulong sellTicket=0;

   uint total=PositionsTotal();
   for(uint i=0; i<total; i++)
     {
      if(PositionGetSymbol(i)!=symbol)
         continue;
      if(PositionGetInteger(POSITION_MAGIC)!=m_magicNumber)
         continue;

      ulong ticket=PositionGetTicket(i);
      if(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY && buyTicket==0)
         buyTicket=ticket;
      else if(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_SELL && sellTicket==0)
         sellTicket=ticket;

      if(buyTicket>0 && sellTicket>0)
         break;
     }

   if(buyTicket>0 && sellTicket>0)
     {
      if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
         g_logger.Trace("OrderManager.SyncPositions("+symbol+") CloseBy #"+(string)buyTicket+" <-> #"+(string)sellTicket);

      if(m_trade.PositionCloseBy(buyTicket,sellTicket))
        {
         Print("[MM][CloseBy] "+symbol+" #"+(string)buyTicket+" <-> #"+(string)sellTicket+" SUCCESS");
        }
      else
        {
         Print("[MM][CloseBy] "+symbol+" #"+(string)buyTicket+" <-> #"+(string)sellTicket+" FAILED retcode="+(string)m_trade.ResultRetcode());
        }
     }
  }
//+------------------------------------------------------------------+
//| Count total open (pending) orders                                |
//+------------------------------------------------------------------+
int MM_OrderManager::TotalOpenOrders(const string symbol="") const
  {
   int count=0;
   for(int i=0; i<ArraySize(m_trackedOrders); i++)
     {
      if(m_trackedOrders[i].status!=ORDER_STS_PENDING)
         continue;
      if(symbol=="" || m_trackedOrders[i].symbol==symbol)
         count++;
     }
   return(count);
  }
//+------------------------------------------------------------------+
//| Count buy-side open orders                                       |
//+------------------------------------------------------------------+
int MM_OrderManager::TotalBuyOrders(const string symbol="") const
  {
   int count=0;
   for(int i=0; i<ArraySize(m_trackedOrders); i++)
     {
      if(m_trackedOrders[i].status!=ORDER_STS_PENDING)
         continue;
      if(!m_trackedOrders[i].isBuy)
         continue;
      if(symbol=="" || m_trackedOrders[i].symbol==symbol)
         count++;
     }
   return(count);
  }
//+------------------------------------------------------------------+
//| Count sell-side open orders                                      |
//+------------------------------------------------------------------+
int MM_OrderManager::TotalSellOrders(const string symbol="") const
  {
   int count=0;
   for(int i=0; i<ArraySize(m_trackedOrders); i++)
     {
      if(m_trackedOrders[i].status!=ORDER_STS_PENDING)
         continue;
      if(m_trackedOrders[i].isBuy)
         continue;
      if(symbol=="" || m_trackedOrders[i].symbol==symbol)
         count++;
     }
   return(count);
  }
//+------------------------------------------------------------------+
//| Total volume of all pending orders for a symbol                  |
//+------------------------------------------------------------------+
double MM_OrderManager::TotalVolume(const string symbol="") const
  {
   double vol=0.0;
   for(int i=0; i<ArraySize(m_trackedOrders); i++)
     {
      if(m_trackedOrders[i].status!=ORDER_STS_PENDING)
         continue;
      if(symbol=="" || m_trackedOrders[i].symbol==symbol)
         vol+=m_trackedOrders[i].volume;
     }
   return(vol);
  }
//+------------------------------------------------------------------+
//| Get net position for a symbol (positive=long, negative=short)    |
//+------------------------------------------------------------------+
double MM_OrderManager::GetNetPosition(const string symbol)
  {
   //--- Handle both netting and hedging modes: iterate all positions
   double buyVol=GetBuyPosition(symbol);
   double sellVol=GetSellPosition(symbol);
   return(buyVol-sellVol);
  }
//+------------------------------------------------------------------+
//| Get buy position volume                                          |
//+------------------------------------------------------------------+
double MM_OrderManager::GetBuyPosition(const string symbol)
  {
   if(!PositionSelect(symbol))
      return(0.0);

   //--- In hedging mode, iterate positions
   double totalBuy=0.0;
   uint total=PositionsTotal();
   for(uint i=0; i<total; i++)
     {
      if(PositionGetSymbol(i)==symbol &&
         PositionGetInteger(POSITION_MAGIC)==m_magicNumber &&
         PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY)
        {
         totalBuy+=PositionGetDouble(POSITION_VOLUME);
        }
     }

   //--- In netting, POSITION_TYPE tells direction
   if(totalBuy==0.0 && PositionSelect(symbol))
     {
      if(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY &&
         PositionGetInteger(POSITION_MAGIC)==m_magicNumber)
        {
         totalBuy=PositionGetDouble(POSITION_VOLUME);
        }
     }
   return(totalBuy);
  }
//+------------------------------------------------------------------+
//| Get sell position volume                                         |
//+------------------------------------------------------------------+
double MM_OrderManager::GetSellPosition(const string symbol)
  {
   if(!PositionSelect(symbol))
      return(0.0);

   double totalSell=0.0;
   uint total=PositionsTotal();
   for(uint i=0; i<total; i++)
     {
      if(PositionGetSymbol(i)==symbol &&
         PositionGetInteger(POSITION_MAGIC)==m_magicNumber &&
         PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_SELL)
        {
         totalSell+=PositionGetDouble(POSITION_VOLUME);
        }
     }

   if(totalSell==0.0 && PositionSelect(symbol))
     {
      if(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_SELL &&
         PositionGetInteger(POSITION_MAGIC)==m_magicNumber)
        {
         totalSell=PositionGetDouble(POSITION_VOLUME);
        }
     }
   return(totalSell);
  }
//+------------------------------------------------------------------+
//| Get tracked order by index                                       |
//+------------------------------------------------------------------+
MMLimitOrder MM_OrderManager::GetTrackedOrder(const int idx) const
  {
   MMLimitOrder empty={0};
   if(idx<0 || idx>=ArraySize(m_trackedOrders))
      return(empty);
   return(m_trackedOrders[idx]);
  }
//+------------------------------------------------------------------+
//| PRIVATE: Check if an order belongs to our EA                     |
//+------------------------------------------------------------------+
bool MM_OrderManager::IsOurOrder(const ulong ticket)
  {
   if(!OrderSelect(ticket))
      return(false);
   return(OrderGetInteger(ORDER_MAGIC)==m_magicNumber);
  }
//+------------------------------------------------------------------+
//| PRIVATE: Find tracked order by ticket number                     |
//+------------------------------------------------------------------+
int MM_OrderManager::FindTrackedByTicket(const ulong ticket)
  {
   for(int i=0; i<ArraySize(m_trackedOrders); i++)
     {
      if(m_trackedOrders[i].ticket==ticket)
         return(i);
     }
   return(-1);
  }
//+------------------------------------------------------------------+
//| PRIVATE: Add order to tracking array                              |
//+------------------------------------------------------------------+
void MM_OrderManager::AddTrackedOrder(const MMLimitOrder &order)
  {
   int size=ArraySize(m_trackedOrders);
   ArrayResize(m_trackedOrders,size+1);
   m_trackedOrders[size]=order;
  }
//+------------------------------------------------------------------+
//| PRIVATE: Remove order from tracking array by index               |
//+------------------------------------------------------------------+
void MM_OrderManager::RemoveTrackedOrder(const int idx)
  {
   int size=ArraySize(m_trackedOrders);
   if(idx<0 || idx>=size)
      return;
   for(int i=idx; i<size-1; i++)
      m_trackedOrders[i]=m_trackedOrders[i+1];
   ArrayResize(m_trackedOrders,size-1);
  }
//+------------------------------------------------------------------+
//| PRIVATE: Remove completed entries — keep at most 1 per symbol+side |
//+------------------------------------------------------------------+
void MM_OrderManager::CleanStaleTracks(void)
  {
   int size=ArraySize(m_trackedOrders);

   //--- Remove older non-pending entries when a newer PENDING exists for same symbol+side
   for(int i=size-1; i>=0; i--)
     {
      if(m_trackedOrders[i].status!=ORDER_STS_PENDING)
         continue;

      //--- For this PENDING entry, remove any OLDER non-PENDING entry with same symbol+side
      for(int j=size-1; j>=0; j--)
        {
         if(i==j) continue;
         if(m_trackedOrders[j].status==ORDER_STS_PENDING) continue;
         if(m_trackedOrders[j].symbol!=m_trackedOrders[i].symbol) continue;
         if(m_trackedOrders[j].isBuy!=m_trackedOrders[i].isBuy) continue;
         RemoveTrackedOrder(j);
         if(i>j) i--; // adjust index if we removed before i
         size--;
        }
     }

   //--- Hard cap at 100 entries (safety net)
   size=ArraySize(m_trackedOrders);
   if(size>100)
     {
      int removeCount=size-100;
      int removed=0;
      for(int i=size-1; i>=0 && removed<removeCount; i--)
        {
         if(m_trackedOrders[i].status!=ORDER_STS_PENDING)
           {
            RemoveTrackedOrder(i);
            removed++;
           }
        }
     }
  }
//+------------------------------------------------------------------+
