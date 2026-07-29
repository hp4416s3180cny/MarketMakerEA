//+------------------------------------------------------------------+
//|                                                      MM_Logger.mqh |
//|                                        Advanced Market Making EA |
//+------------------------------------------------------------------+
//| Purpose: Categorized logging with level filtering, Print and/or  |
//|          file output (to Files\MarketMaker_YYYYMMDD_HHMMSS.log).  |
//|          g_LogOutput controls destination: PRINT, FILE, or BOTH.  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024"
#property link      ""
#property version   "1.00"
//+------------------------------------------------------------------+
//| Class MM_Logger                                                  |
//+------------------------------------------------------------------+
class MM_Logger
  {
private:
   int              m_logLevel;          // Current log verbosity
   int              m_logOutput;         // Output destination (ENUM_LOG_OUTPUT)
   string           m_prefix;            // Log prefix tag
   int              m_fileHandle;        // Log file handle (-1 if not open)
   string           m_fileName;          // Current log file name

   void             WriteFile(const string text)
     {
      if(m_fileHandle==INVALID_HANDLE)
         return;
      //--- Write timestamped line
      string dt=TimeToString(TimeCurrent(),TIME_DATE|TIME_SECONDS);
      //--- FileWrite auto-appends "\r\n" in TXT mode with FILE_CSV
      FileWrite(m_fileHandle,"["+m_prefix+"] "+dt+" "+text);
      FileFlush(m_fileHandle);
     }

public:
   void             MM_Logger(void)
     {
      m_logLevel=LOG_LEVEL_NORMAL;
      m_logOutput=LOG_OUTPUT_PRINT;
      m_prefix="MM";
      m_fileHandle=INVALID_HANDLE;
      m_fileName="";
     }

   void             ~MM_Logger(void)
     {
      if(m_fileHandle!=INVALID_HANDLE)
        {
         FileClose(m_fileHandle);
         m_fileHandle=INVALID_HANDLE;
        }
     }

   void             Init(const ENUM_LOG_LEVEL level,const string prefix,
                         const ENUM_LOG_OUTPUT output=LOG_OUTPUT_PRINT)
     {
      m_logLevel=(int)level;
      m_prefix=prefix;
      m_logOutput=(int)output;

      //--- Open log file if output mode requires it
      if(output==LOG_OUTPUT_FILE || output==LOG_OUTPUT_BOTH)
        {
         //--- Build filename: MarketMaker_YYYYMMDD_HHMMSS.log
         string tm=TimeToString(TimeCurrent(),TIME_DATE|TIME_SECONDS);
         StringReplace(tm,".","");
         StringReplace(tm," ","_");
         StringReplace(tm,":","");
         m_fileName="MarketMaker_"+tm+".log";

         m_fileHandle=FileOpen(m_fileName,FILE_TXT|FILE_WRITE|FILE_READ|FILE_SHARE_READ);

         if(m_fileHandle==INVALID_HANDLE)
           {
            Print("[MM][WARN] Failed to open log file: "+m_fileName+
                  " (error "+(string)GetLastError()+")");
            m_logOutput=LOG_OUTPUT_PRINT;  // Fall back to Print only
           }
         else
           {
            //--- Seek to end in case file already exists (shouldn't with sec-precision name)
            FileSeek(m_fileHandle,0,SEEK_END);
            FileWrite(m_fileHandle,"["+m_prefix+"] "+TimeToString(TimeCurrent(),TIME_DATE|TIME_SECONDS)+
                      " === Log session started ===");
            FileFlush(m_fileHandle);
           }
        }
     }

   void             Info(const string message)
     {
      if(m_logLevel<LOG_LEVEL_NORMAL)
         return;
      string line="["+m_prefix+"][INFO] "+message;
      if(m_logOutput==LOG_OUTPUT_PRINT || m_logOutput==LOG_OUTPUT_BOTH)
         Print(line);
      if(m_logOutput==LOG_OUTPUT_FILE || m_logOutput==LOG_OUTPUT_BOTH)
         WriteFile(line);
     }

   void             Debug(const string message)
     {
      if(m_logLevel<LOG_LEVEL_VERBOSE)
         return;
      string line="["+m_prefix+"][DEBUG] "+message;
      if(m_logOutput==LOG_OUTPUT_PRINT || m_logOutput==LOG_OUTPUT_BOTH)
         Print(line);
      if(m_logOutput==LOG_OUTPUT_FILE || m_logOutput==LOG_OUTPUT_BOTH)
         WriteFile(line);
     }

   void             Error(const string message)
     {
      if(m_logLevel<LOG_LEVEL_SILENT)
         return;
      string line="["+m_prefix+"][ERROR] "+message;
      if(m_logOutput==LOG_OUTPUT_PRINT || m_logOutput==LOG_OUTPUT_BOTH)
         Print(line);
      if(m_logOutput==LOG_OUTPUT_FILE || m_logOutput==LOG_OUTPUT_BOTH)
         WriteFile(line);
     }

   void             Order(const string action,const ulong ticket,const string symbol,
                          const double price,const double volume)
     {
      if(m_logLevel<LOG_LEVEL_NORMAL)
         return;
      string line="["+m_prefix+"][ORDER] "+action+" #"+(string)ticket+" "+symbol+
                  " price="+DoubleToString(price,(int)SymbolInfoInteger(symbol,SYMBOL_DIGITS))+
                  " vol="+DoubleToString(volume,2);
      if(m_logOutput==LOG_OUTPUT_PRINT || m_logOutput==LOG_OUTPUT_BOTH)
         Print(line);
      if(m_logOutput==LOG_OUTPUT_FILE || m_logOutput==LOG_OUTPUT_BOTH)
         WriteFile(line);
     }

   void             Trace(const string message)
     {
      if(m_logLevel<LOG_LEVEL_TRACE)
         return;
      string line="["+m_prefix+"][TRACE] "+message;
      if(m_logOutput==LOG_OUTPUT_PRINT || m_logOutput==LOG_OUTPUT_BOTH)
         Print(line);
      if(m_logOutput==LOG_OUTPUT_FILE || m_logOutput==LOG_OUTPUT_BOTH)
         WriteFile(line);
     }

   void             State(const string symbol,const double bidPrice,const double askPrice,
                          const double spread,const double skew)
     {
      if(m_logLevel<LOG_LEVEL_VERBOSE)
         return;
      string line="["+m_prefix+"][STATE] "+symbol+" bid="+DoubleToString(bidPrice,5)+
                  " ask="+DoubleToString(askPrice,5)+" spread="+DoubleToString(spread,1)+
                  " skew="+DoubleToString(skew,2);
      if(m_logOutput==LOG_OUTPUT_PRINT || m_logOutput==LOG_OUTPUT_BOTH)
         Print(line);
      if(m_logOutput==LOG_OUTPUT_FILE || m_logOutput==LOG_OUTPUT_BOTH)
         WriteFile(line);
     }

   //--- Accessors
   string           FileName(void) const { return m_fileName; }
  };
//+------------------------------------------------------------------+
