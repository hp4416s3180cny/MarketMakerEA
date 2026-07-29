//+------------------------------------------------------------------+
//|                                          MM_MultiSymbolManager.mqh |
//|                                        Advanced Market Making EA |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024"
#property link      ""
#property version   "1.00"
//+------------------------------------------------------------------+
//| Class MM_MultiSymbolManager                                      |
//| Purpose: Parse symbol list, manage per-symbol configs            |
//+------------------------------------------------------------------+
class MM_MultiSymbolManager
  {
private:
   string           m_symbols[];         // Active symbol array
   MMSymbolConfig   m_configs[];         // Per-symbol configurations
   int              m_symbolCount;       // Number of active symbols

public:
   void             MM_MultiSymbolManager(void);
   void             ~MM_MultiSymbolManager(void);
   bool             Init(const string symbolList,const MMSymbolConfig &defaultConfig);
   int              GetCount(void)                        const { return(m_symbolCount); }
   string           GetSymbol(const int idx)              const;
   MMSymbolConfig   GetConfig(const int idx)              const;
   bool             IsSymbolSelected(const string symbol) const;
  };
//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
void MM_MultiSymbolManager::MM_MultiSymbolManager(void)
  {
   m_symbolCount=0;
  }
//+------------------------------------------------------------------+
//| Destructor                                                       |
//+------------------------------------------------------------------+
void MM_MultiSymbolManager::~MM_MultiSymbolManager(void)
  {
  }
//+------------------------------------------------------------------+
//| Parse comma-separated symbol list and initialize                 |
//+------------------------------------------------------------------+
bool MM_MultiSymbolManager::Init(const string symbolList,const MMSymbolConfig &defaultConfig)
  {
//--- Clear existing
   ArrayResize(m_symbols,0);
   ArrayResize(m_configs,0);
   m_symbolCount=0;

//--- Parse comma-separated list
   string list=symbolList;
   string symbol;
   int pos;

   while(StringLen(list)>0)
     {
      //--- Trim spaces
      StringTrimLeft(list);
      StringTrimRight(list);

      //--- Find next comma
      pos=StringFind(list,",");
      if(pos<0)
        {
         //--- Last symbol
         StringTrimLeft(list); StringTrimRight(list); symbol=list;
         list="";
        }
      else
        {
         symbol=StringSubstr(list,0,pos); StringTrimLeft(symbol); StringTrimRight(symbol);
         list=StringSubstr(list,pos+1);
        }

      //--- Skip empty
      if(StringLen(symbol)==0)
         continue;

      //--- Check for duplicates
      bool duplicate=false;
      for(int i=0; i<m_symbolCount; i++)
        {
         if(m_symbols[i]==symbol)
           {
            duplicate=true;
            break;
           }
        }
      if(duplicate)
        {
         if(g_LogLevel>=LOG_LEVEL_VERBOSE)
            Print("[MM][DEBUG] MultiSymbolManager.Init() Duplicate found: "+symbol+", skipping");
         continue;
        }

      //--- Add symbol
      int idx=m_symbolCount;

      //--- Try to select in MarketWatch
      SymbolSelect(symbol,true);

      //--- Verify symbol exists
      if(!SymbolInfoInteger(symbol,SYMBOL_DIGITS))
        {
         Print(__FUNCTION__+": Warning - symbol "+symbol+" may not be available");
        }

      ArrayResize(m_symbols,idx+1);
      ArrayResize(m_configs,idx+1);
      m_symbols[idx]=symbol;
      m_configs[idx]=defaultConfig;
      m_configs[idx].symbol=symbol;
      m_symbolCount++;

      if(g_LogLevel>=LOG_LEVEL_VERBOSE)
         Print("[MM][DEBUG] MultiSymbolManager.Init() Parsed symbol: "+symbol+" (idx="+(string)idx+")");

      if(m_symbolCount>=MM_MAX_SYMBOLS)
        {
         Print(__FUNCTION__+": Max symbols reached ("+(string)MM_MAX_SYMBOLS+")");
         break;
        }
     }

//--- Report
   if(m_symbolCount==0)
     {
      Print(__FUNCTION__+": No valid symbols found in list");
      return(false);
     }

   string msg="";
   for(int i=0; i<m_symbolCount; i++)
     {
      if(i>0) msg+=", ";
      msg+=m_symbols[i];
     }
   Print(__FUNCTION__+": Loaded "+(string)m_symbolCount+" symbols: "+msg);
   return(true);
  }
//+------------------------------------------------------------------+
//| Get symbol name by index                                         |
//+------------------------------------------------------------------+
string MM_MultiSymbolManager::GetSymbol(const int idx) const
  {
   if(idx<0 || idx>=m_symbolCount)
      return("");
   return(m_symbols[idx]);
  }
//+------------------------------------------------------------------+
//| Get symbol config by index                                       |
//+------------------------------------------------------------------+
MMSymbolConfig MM_MultiSymbolManager::GetConfig(const int idx) const
  {
   MMSymbolConfig empty={};
   if(idx<0 || idx>=m_symbolCount)
      return(empty);
   return(m_configs[idx]);
  }
//+------------------------------------------------------------------+
//| Check if symbol is in active list                                |
//+------------------------------------------------------------------+
bool MM_MultiSymbolManager::IsSymbolSelected(const string symbol) const
  {
   for(int i=0; i<m_symbolCount; i++)
     {
      if(m_symbols[i]==symbol)
         return(true);
     }
   return(false);
  }
//+------------------------------------------------------------------+
