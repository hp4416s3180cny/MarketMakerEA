//+------------------------------------------------------------------+
//|                                                        MM_Math.mqh |
//|                                        Advanced Market Making EA |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024"
#property link      ""
#property version   "1.00"
//+------------------------------------------------------------------+
//| Class MM_Math                                                    |
//| Purpose: Static utility methods for math and statistics          |
//+------------------------------------------------------------------+
class MM_Math
  {
public:
   //--- Normalize price to tick size
   static double    NormalizePrice(const double price,const double tickSize,const int digits)
     {
      if(tickSize!=0.0)
         return(NormalizeDouble(MathRound(price/tickSize)*tickSize,digits));
      return(NormalizeDouble(price,digits));
     }

   //--- Round to nearest tick
   static double    RoundToTick(const double price,const double tickSize)
     {
      if(tickSize!=0.0)
         return(MathRound(price/tickSize)*tickSize);
      return(price);
     }

   //--- Standard deviation of a sample
   static double    StdDev(double &values[],const bool asSample=true)
     {
      int size=ArraySize(values);
      if(size<2)
         return(0.0);

      double mean=0.0;
      for(int i=0; i<size; i++)
         mean+=values[i];
      mean/=size;

      double sumSqDiff=0.0;
      for(int i=0; i<size; i++)
         sumSqDiff+=(values[i]-mean)*(values[i]-mean);

      double divisor=asSample ? (double)(size-1) : (double)size;
      if(divisor<=0.0)
         return(0.0);
      return(MathSqrt(sumSqDiff/divisor));
     }

   //--- Z-score of latest value relative to array
   static double    ZScore(double &values[],const int period)
     {
      int size=ArraySize(values);
      if(size<period || period<2)
         return(0.0);

      double sub[];
      ArrayResize(sub,period);
      for(int i=0; i<period; i++)
         sub[i]=values[size-period+i];

      double std=StdDev(sub,true);
      if(std==0.0)
         return(0.0);

      double mean=0.0;
      for(int i=0; i<period; i++)
         mean+=sub[i];
      mean/=period;

      return((sub[period-1]-mean)/std);
     }

   //--- Clamp value between min and max
   static double    Clamp(const double value,const double minVal,const double maxVal)
     {
      if(value<minVal) return(minVal);
      if(value>maxVal) return(maxVal);
      return(value);
     }

   //--- Get ATR value from indicator handle
   static bool      GetATR(const int handle,const int index,double &value)
     {
      double buffer[];
      ArraySetAsSeries(buffer,true);
      if(CopyBuffer(handle,0,index,1,buffer)==1)
        {
         value=buffer[0];
         return(true);
        }
      return(false);
     }

   //--- Create ATR indicator handle
   static int       CreateATRHandle(const string symbol,const ENUM_TIMEFRAMES tf,const int period)
     {
      return(iATR(symbol,tf,period));
     }
  };
//+------------------------------------------------------------------+
