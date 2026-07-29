//+------------------------------------------------------------------+
//|                                          MM_PriceTriggerExecutor.mqh |
//|                                        Advanced Market Making EA |
//| Purpose: Price-triggered execution engine. Instead of placing    |
//|          limit orders on the market, this executor monitors tick |
//|          prices and executes Buy/Sell/PositionClose when the     |
//|          market reaches a desired trigger price.                 |
//|                                                                  |
//|          This eliminates the CloseBy cross-spread cost from v1   |
//|          and avoids exposing resting orders on the order book.   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024"
#property link      ""
#property version   "1.00"
//+------------------------------------------------------------------+
//| Price trigger struct                                             |
//+------------------------------------------------------------------+
struct PriceTrigger
  {
   string           symbol;            // Trading symbol
   double           triggerPrice;      // Target price to execute at
   double           volume;            // Volume to trade
   bool             isBuy;             // true=Buy/CloseShort, false=Sell/CloseLong
   bool             isClose;           // true=close position, false=open new
   ulong            positionTicket;    // For close: which position to close
   bool             active;            // Whether this trigger is active
   datetime         setTime;           // When trigger was set

   //--- For "先平再开" sequencing: after close succeeds, set this open trigger
   double           nextOpenPrice;     // Price for the follow-up open trigger
   double           nextOpenVolume;    // Volume for the follow-up open
   bool             nextOpenIsBuy;     // Direction for the follow-up open
   bool             hasNextOpen;       // Whether to set open trigger after close
  };
//+------------------------------------------------------------------+
//| Class MM_PriceTriggerExecutor                                    |
//+------------------------------------------------------------------+
class MM_PriceTriggerExecutor
  {
private:
   PriceTrigger     m_triggers[];       // Active triggers
   MM_OrderManager *m_orderManager;     // Order manager for execution
   int              m_magicNumber;      // Our magic number
   bool             m_initialized;      // Ready flag
   int              m_maxDeviationPts;  // Max slippage in points

   //--- Internal helpers
   int              FindTrigger(const string symbol,const bool isBuy,const bool isClose);
   void             RemoveTrigger(const int idx);
   void             ExecuteTrigger(const int idx);
   bool             CheckDeviation(const int idx,const double bid,const double ask);

public:
   void              MM_PriceTriggerExecutor(void);
   void              ~MM_PriceTriggerExecutor(void);
   void              Init(MM_OrderManager *orderManager,const int magicNumber,
                          const int maxDeviationPts=5);
   void              Deinit(void);

   //--- Trigger management
   void              SetTrigger(const string symbol,const double price,const double volume,
                                const bool isBuy,const bool isClose,const ulong positionTicket=0);
   void              SetCloseThenOpen(const string symbol,const double closePrice,
                                      const ulong closeTicket,const double openPrice,
                                      const double openVolume,const bool openIsBuy);
   void              CancelTriggers(const string symbol="");
   int               ActiveTriggerCount(const string symbol="") const;

   //--- Tick processing (call from Engine.OnTick)
   void              OnTick(void);

   //--- Configuration
   void              SetMaxDeviation(const int pts) { m_maxDeviationPts=pts; }
  };
//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
void MM_PriceTriggerExecutor::MM_PriceTriggerExecutor(void)
  {
   m_orderManager=NULL;
   m_magicNumber=0;
   m_initialized=false;
   m_maxDeviationPts=5;
   ArrayResize(m_triggers,0);
  }
//+------------------------------------------------------------------+
//| Destructor                                                       |
//+------------------------------------------------------------------+
void MM_PriceTriggerExecutor::~MM_PriceTriggerExecutor(void)
  {
   Deinit();
  }
//+------------------------------------------------------------------+
//| Initialize with order manager and magic number                   |
//+------------------------------------------------------------------+
void MM_PriceTriggerExecutor::Init(MM_OrderManager *orderManager,
                                    const int magicNumber,
                                    const int maxDeviationPts=5)
  {
   m_orderManager=orderManager;
   m_magicNumber=magicNumber;
   m_maxDeviationPts=maxDeviationPts;
   m_initialized=true;

   Print("[MM][PTE] PriceTriggerExecutor initialized, maxDeviation="+(string)maxDeviationPts+"pts");
  }
//+------------------------------------------------------------------+
//| Deinitialize - clear all triggers                                |
//+------------------------------------------------------------------+
void MM_PriceTriggerExecutor::Deinit(void)
  {
   if(g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][DEBUG] PriceTriggerExecutor.Deinit() clearing "+(string)ArraySize(m_triggers)+" triggers");

   ArrayResize(m_triggers,0);
   m_initialized=false;
  }
//+------------------------------------------------------------------+
//| Set a price trigger: when market reaches target, execute         |
//|                                                                  |
//| Trigger logic (same as original strategy direction):             |
//|   isBuy=false, isClose=false: Want to SELL (open)               |
//|     -> Watch Bid price. When Bid >= triggerPrice -> Sell()       |
//|   isBuy=true,  isClose=false: Want to BUY (open)                |
//|     -> Watch Ask price. When Ask <= triggerPrice -> Buy()        |
//|   isBuy=false, isClose=true : Close LONG position               |
//|     -> Watch Bid price. When Bid >= triggerPrice -> CloseLong()  |
//|   isBuy=true,  isClose=true : Close SHORT position              |
//|     -> Watch Ask price. When Ask <= triggerPrice -> CloseShort() |
//+------------------------------------------------------------------+
void MM_PriceTriggerExecutor::SetTrigger(const string symbol,const double price,
                                          const double volume,const bool isBuy,
                                          const bool isClose,const ulong positionTicket=0)
  {
   if(!m_initialized || symbol=="")
      return;

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("PTE.SetTrigger "+symbol+" price="+DoubleToString(price,6)+
            " vol="+DoubleToString(volume,2)+" isBuy="+(isBuy?"1":"0")+
            " isClose="+(isClose?"1":"0")+" ticket=#"+(string)positionTicket);

   //--- Check if a trigger for this symbol+direction already exists (avoid duplicates)
   int existing=FindTrigger(symbol,isBuy,isClose);
   if(existing>=0)
     {
      //--- Update existing trigger with new params
      m_triggers[existing].triggerPrice=price;
      m_triggers[existing].volume=volume;
      m_triggers[existing].positionTicket=positionTicket;
      m_triggers[existing].active=true;
      m_triggers[existing].setTime=TimeCurrent();
      m_triggers[existing].hasNextOpen=false;

      if(g_LogLevel>=LOG_LEVEL_VERBOSE)
         Print("[MM][PTE] Updated trigger["+(string)existing+"] "+symbol+
               " price="+DoubleToString(price,6)+" isBuy="+(isBuy?"BUY":"SELL")+
               " isClose="+(isClose?"1":"0"));
      return;
     }

   //--- Add new trigger
   PriceTrigger pt;
   pt.symbol=symbol;
   pt.triggerPrice=price;
   pt.volume=volume;
   pt.isBuy=isBuy;
   pt.isClose=isClose;
   pt.positionTicket=positionTicket;
   pt.active=true;
   pt.setTime=TimeCurrent();
   pt.nextOpenPrice=0.0;
   pt.nextOpenVolume=0.0;
   pt.nextOpenIsBuy=false;
   pt.hasNextOpen=false;

   int sz=ArraySize(m_triggers);
   ArrayResize(m_triggers,sz+1);
   m_triggers[sz]=pt;

   Print("[MM][PTE] Set trigger["+(string)sz+"] "+symbol+
         " price="+DoubleToString(price,6)+" vol="+DoubleToString(volume,2)+
         " "+(isBuy?(isClose?"CLOSE_SHORT":"OPEN_BUY"):(isClose?"CLOSE_LONG":"OPEN_SELL")));
  }
//+------------------------------------------------------------------+
//| Set a "close first, then open" sequence                          |
//| 1. Close the existing position at closePrice                     |
//| 2. When close succeeds, automatically set the open trigger       |
//+------------------------------------------------------------------+
void MM_PriceTriggerExecutor::SetCloseThenOpen(const string symbol,const double closePrice,
                                                const ulong closeTicket,const double openPrice,
                                                const double openVolume,const bool openIsBuy)
  {
   if(!m_initialized || symbol=="" || closeTicket==MM_INVALID_TICKET)
      return;

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("PTE.SetCloseThenOpen "+symbol+" closePrice="+DoubleToString(closePrice,6)+
            " closeTicket=#"+(string)closeTicket+" openPrice="+DoubleToString(openPrice,6)+
            " openVol="+DoubleToString(openVolume,2)+" openIsBuy="+(openIsBuy?"1":"0"));

   //--- Determine close direction based on position type
   bool closeIsBuy=false;  // false=close long, true=close short
   if(PositionSelectByTicket(closeTicket))
      closeIsBuy=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_SELL);
   //--- closeIsBuy=true means closing a SHORT (need Ask to drop)
   //--- closeIsBuy=false means closing a LONG (need Bid to rise)

   //--- Set the close trigger with next-open chained
   PriceTrigger pt;
   pt.symbol=symbol;
   pt.triggerPrice=closePrice;
   pt.volume=0.0;                                   // Volume not needed for close
   pt.isBuy=closeIsBuy;
   pt.isClose=true;
   pt.positionTicket=closeTicket;
   pt.active=true;
   pt.setTime=TimeCurrent();
   pt.nextOpenPrice=openPrice;
   pt.nextOpenVolume=openVolume;
   pt.nextOpenIsBuy=openIsBuy;
   pt.hasNextOpen=true;

   int sz=ArraySize(m_triggers);
   ArrayResize(m_triggers,sz+1);
   m_triggers[sz]=pt;

   Print("[MM][PTE] SetCloseThenOpen["+(string)sz+"] "+symbol+
         " closePrice="+DoubleToString(closePrice,6)+" closeTicket=#"+(string)closeTicket+
         " openPrice="+DoubleToString(openPrice,6)+" openVol="+DoubleToString(openVolume,2));
  }
//+------------------------------------------------------------------+
//| Cancel all triggers for a symbol (or all if symbol is empty)     |
//+------------------------------------------------------------------+
void MM_PriceTriggerExecutor::CancelTriggers(const string symbol="")
  {
   if(!m_initialized)
      return;

   int count=0;
   for(int i=ArraySize(m_triggers)-1; i>=0; i--)
     {
      if(symbol=="" || m_triggers[i].symbol==symbol)
        {
         RemoveTrigger(i);
         count++;
        }
     }

   if(count>0 && g_LogLevel>=LOG_LEVEL_VERBOSE)
      Print("[MM][PTE] Cancelled "+(string)count+" triggers"+(symbol!=""?" for "+symbol:""));
  }
//+------------------------------------------------------------------+
//| Count active triggers for a symbol (or all)                      |
//+------------------------------------------------------------------+
int MM_PriceTriggerExecutor::ActiveTriggerCount(const string symbol="") const
  {
   int count=0;
   for(int i=0; i<ArraySize(m_triggers); i++)
     {
      if(!m_triggers[i].active)
         continue;
      if(symbol=="" || m_triggers[i].symbol==symbol)
         count++;
     }
   return(count);
  }
//+------------------------------------------------------------------+
//| Process all active triggers on every tick                        |
//| Called from Engine.OnTick() before strategy processing           |
//+------------------------------------------------------------------+
void MM_PriceTriggerExecutor::OnTick(void)
  {
   if(!m_initialized)
      return;

   //--- Process triggers in reverse order (safe for removal)
   for(int i=ArraySize(m_triggers)-1; i>=0; i--)
     {
      if(!m_triggers[i].active)
        {
         RemoveTrigger(i);
         continue;
        }

      string sym=m_triggers[i].symbol;
      double bid=SymbolInfoDouble(sym,SYMBOL_BID);
      double ask=SymbolInfoDouble(sym,SYMBOL_ASK);

      if(bid<=0.0 || ask<=0.0)
         continue;

      bool shouldExecute=false;

      //--- Determine if price condition is met
      if(m_triggers[i].isBuy && !m_triggers[i].isClose)
        {
         //--- OPEN BUY: Watch Ask. Execute when Ask <= triggerPrice
         shouldExecute=(ask<=m_triggers[i].triggerPrice);
        }
      else if(!m_triggers[i].isBuy && !m_triggers[i].isClose)
        {
         //--- OPEN SELL: Watch Bid. Execute when Bid >= triggerPrice
         shouldExecute=(bid>=m_triggers[i].triggerPrice);
        }
      else if(m_triggers[i].isBuy && m_triggers[i].isClose)
        {
         //--- CLOSE SHORT: Watch Ask. Execute when Ask <= triggerPrice
         shouldExecute=(ask<=m_triggers[i].triggerPrice);
        }
      else if(!m_triggers[i].isBuy && m_triggers[i].isClose)
        {
         //--- CLOSE LONG: Watch Bid. Execute when Bid >= triggerPrice
         shouldExecute=(bid>=m_triggers[i].triggerPrice);
        }

      if(shouldExecute)
        {
         //--- Check deviation/slippage protection
         if(!CheckDeviation(i,bid,ask))
           {
            Print("[MM][PTE] Skipping trigger["+(string)i+"] "+sym+
                  " price="+DoubleToString(m_triggers[i].triggerPrice,6)+
                  " bid="+DoubleToString(bid,6)+" ask="+DoubleToString(ask,6)+
                  " — deviation exceeded maxDev="+(string)m_maxDeviationPts+"pts");
            RemoveTrigger(i);
            continue;
           }

         ExecuteTrigger(i);
         //--- Remove trigger after execution (unless chained)
         if(i<ArraySize(m_triggers))
            RemoveTrigger(i);
        }
     }
  }
//+------------------------------------------------------------------+
//| Check if current price is within max deviation of trigger        |
//+------------------------------------------------------------------+
bool MM_PriceTriggerExecutor::CheckDeviation(const int idx,const double bid,const double ask)
  {
   if(idx<0 || idx>=ArraySize(m_triggers) || m_maxDeviationPts<=0)
      return(true);

   double symPoint=SymbolInfoDouble(m_triggers[idx].symbol,SYMBOL_POINT);
   if(symPoint<=0.0)
      return(true);

   double maxDevDist=m_maxDeviationPts*symPoint;
   double trigPrice=m_triggers[idx].triggerPrice;
   double deviation=0.0;

   if(m_triggers[idx].isBuy)
     {
      //--- Buy/CloseShort: triggered at Ask <= triggerPrice
      //--- Deviation: how far below trigger is Ask?
      if(ask<trigPrice)
         deviation=trigPrice-ask;
     }
   else
     {
      //--- Sell/CloseLong: triggered at Bid >= triggerPrice
      //--- Deviation: how far above trigger is Bid?
      if(bid>trigPrice)
         deviation=bid-trigPrice;
     }

   return(deviation<=maxDevDist);
  }
//+------------------------------------------------------------------+
//| Execute the action for a triggered price                         |
//+------------------------------------------------------------------+
void MM_PriceTriggerExecutor::ExecuteTrigger(const int idx)
  {
   if(idx<0 || idx>=ArraySize(m_triggers) || m_orderManager==NULL)
      return;

   string trigSymbol=m_triggers[idx].symbol;
   double trigPrice=m_triggers[idx].triggerPrice;
   double trigVol=m_triggers[idx].volume;
   bool trigIsBuy=m_triggers[idx].isBuy;
   bool trigIsClose=m_triggers[idx].isClose;
   ulong trigTicket=m_triggers[idx].positionTicket;
   bool trigHasNext=m_triggers[idx].hasNextOpen;

   if(g_LogLevel>=LOG_LEVEL_TRACE && g_logger!=NULL)
      g_logger.Trace("PTE.ExecuteTrigger["+(string)idx+"] "+trigSymbol+
            " isBuy="+(trigIsBuy?"1":"0")+" isClose="+(trigIsClose?"1":"0")+
            " vol="+DoubleToString(trigVol,2)+" ticket=#"+(string)trigTicket);

   Print("[MM][PTE] EXECUTING trigger["+(string)idx+"] "+trigSymbol+
         " "+(trigIsBuy?(trigIsClose?"CLOSE_SHORT":"OPEN_BUY"):(trigIsClose?"CLOSE_LONG":"OPEN_SELL"))+
         " price="+DoubleToString(trigPrice,6)+
         " vol="+DoubleToString(trigVol,2)+
         (trigTicket>0?" ticket=#"+(string)trigTicket:""));

   ulong newTicket=MM_INVALID_TICKET;

   if(!trigIsClose)
     {
      //--- OPEN: market order
      if(trigIsBuy)
         newTicket=m_orderManager.MarketBuy(trigSymbol,trigVol,0.0,0.0,"PTRIG_BUY");
      else
         newTicket=m_orderManager.MarketSell(trigSymbol,trigVol,0.0,0.0,"PTRIG_SELL");

      if(newTicket>0)
        {
         Print("[MM][PTE] OPEN "+trigSymbol+" "+(trigIsBuy?"BUY":"SELL")+
               " vol="+DoubleToString(trigVol,2)+" ticket=#"+(string)newTicket);
        }
      else
        {
         Print("[MM][PTE] OPEN FAILED "+trigSymbol+" "+(trigIsBuy?"BUY":"SELL"));
        }
     }
   else
     {
      //--- CLOSE: close position by ticket
      if(m_orderManager.ClosePosition(trigTicket))
        {
         Print("[MM][PTE] CLOSE "+trigSymbol+" ticket=#"+(string)trigTicket+" SUCCESS");

         //--- If this close had a chained next-open, set it now
         if(trigHasNext && m_triggers[idx].nextOpenVolume>0.0)
           {
            SetTrigger(trigSymbol,m_triggers[idx].nextOpenPrice,
                       m_triggers[idx].nextOpenVolume,
                       m_triggers[idx].nextOpenIsBuy,false,0);
            Print("[MM][PTE] Close-then-open: set OPEN trigger "+trigSymbol+
                  " price="+DoubleToString(m_triggers[idx].nextOpenPrice,6)+
                  " vol="+DoubleToString(m_triggers[idx].nextOpenVolume,2)+
                  " "+(m_triggers[idx].nextOpenIsBuy?"BUY":"SELL"));
           }
        }
      else
        {
         Print("[MM][PTE] CLOSE FAILED "+trigSymbol+" ticket=#"+(string)trigTicket);
        }
     }

   m_triggers[idx].active=false;
  }
//+------------------------------------------------------------------+
//| PRIVATE: Find existing trigger by symbol+direction               |
//+------------------------------------------------------------------+
int MM_PriceTriggerExecutor::FindTrigger(const string symbol,const bool isBuy,const bool isClose)
  {
   for(int i=0; i<ArraySize(m_triggers); i++)
     {
      if(m_triggers[i].symbol==symbol &&
         m_triggers[i].isBuy==isBuy &&
         m_triggers[i].isClose==isClose &&
         m_triggers[i].active)
        return(i);
     }
   return(-1);
  }
//+------------------------------------------------------------------+
//| PRIVATE: Remove trigger at index                                 |
//+------------------------------------------------------------------+
void MM_PriceTriggerExecutor::RemoveTrigger(const int idx)
  {
   int sz=ArraySize(m_triggers);
   if(idx<0 || idx>=sz)
      return;
   for(int i=idx; i<sz-1; i++)
      m_triggers[i]=m_triggers[i+1];
   ArrayResize(m_triggers,sz-1);
  }
//+------------------------------------------------------------------+
