//+------------------------------------------------------------------+
//|                                              MM_ConfigManager.mqh |
//|                                        Advanced Market Making EA |
//+------------------------------------------------------------------+
//| Purpose: Reads trd.json configuration and extracts typed values  |
//|          Keys use dotted notation: "section.parameter"           |
//|          Example: "general.symbols", "grid.spacing"             |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024"
#property link      ""
#property version   "1.00"

enum ENUM_CFG_PARSE_RESULT
  {
   CFG_OK,           // Loaded and parsed successfully
   CFG_FILE_NOT_FOUND, // trd.json does not exist
   CFG_PARSE_ERROR   // File exists but is malformed
  };
//+------------------------------------------------------------------+
//| Class MM_ConfigManager                                           |
//| Performs simple JSON key-value extraction for trd.json format:   |
//|   "key_name": { "value": actualValue, "type": "...", ... }       |
//+------------------------------------------------------------------+
class MM_ConfigManager
  {
private:
   string            m_json;            // Whitespace-stripped JSON content
   bool              m_loaded;          // File was loaded successfully
   string            m_error;           // Last error message

   string            StripJSON(const string &raw);
   string            FindRawValue(const string section,const string param);
   string            FindRawValue3(const string section,const string subsection,const string param);

public:
   void              MM_ConfigManager(void);
   void              ~MM_ConfigManager(void) { }

   ENUM_CFG_PARSE_RESULT Load(const string filepath);

   bool              HasKey(const string key);   // key = "section.param" or "section.sub.param"

   string            GetString(const string key,const string defVal);
   double            GetDouble(const string key,const double defVal);
   int               GetInt(const string key,const int defVal);
   bool              GetBool(const string key,const bool defVal);

   //--- 3-level key access: section.subsection.param
   bool              HasKey3(const string section,const string subsection,const string param);
   string            GetString3(const string section,const string subsection,const string param,const string defVal);
   double            GetDouble3(const string section,const string subsection,const string param,const double defVal);
   int               GetInt3(const string section,const string subsection,const string param,const int defVal);
   bool              GetBool3(const string section,const string subsection,const string param,const bool defVal);

   bool              IsLoaded(void) const { return(m_loaded); }
   string            LastError(void) const { return(m_error); }
  };
//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
void MM_ConfigManager::MM_ConfigManager(void)
  {
   m_loaded=false;
   m_error="";
   m_json="";
  }
//+------------------------------------------------------------------+
//| Load and parse trd.json                                          |
//+------------------------------------------------------------------+
ENUM_CFG_PARSE_RESULT MM_ConfigManager::Load(const string filepath)
  {
   m_loaded=false;
   m_error="";
   m_json="";

//--- Open file
   int handle=FileOpen(filepath,FILE_READ|FILE_TXT|FILE_ANSI);
   if(handle==INVALID_HANDLE)
     {
      m_error="File not found: "+filepath;
      return(CFG_FILE_NOT_FOUND);
     }

//--- Read entire file
   string raw="";
   while(!FileIsEnding(handle))
     {
      string line=FileReadString(handle);
      raw+=line+"\n";
     }
   FileClose(handle);

   if(StringLen(raw)==0)
     {
      m_error="Empty file: "+filepath;
      return(CFG_PARSE_ERROR);
     }

//--- Strip whitespace outside quoted strings
   m_json=StripJSON(raw);

   if(StringLen(m_json)<10)
     {
      m_error="Invalid JSON (too short after stripping): "+filepath;
      return(CFG_PARSE_ERROR);
     }

   m_loaded=true;
   return(CFG_OK);
  }
//+------------------------------------------------------------------+
//| Strip whitespace outside of quoted string content                |
//+------------------------------------------------------------------+
string MM_ConfigManager::StripJSON(const string &raw)
  {
   string result="";
   int len=StringLen(raw);
   bool inString=false;

   for(int i=0; i<len; i++)
     {
      ushort ch=StringGetCharacter(raw,i);

      if(inString)
        {
         //--- Preserve everything inside a quoted string
         result+=ShortToString(ch);
         //--- String ends at unescaped quote
         if(ch=='"' && i>0 && StringGetCharacter(raw,i-1)!='\\')
            inString=false;
        }
      else
        {
         if(ch=='"')
           {
            inString=true;
            result+=ShortToString(ch);
           }
         else if(ch!=' ' && ch!='\t' && ch!='\n' && ch!='\r')
           {
            //--- Keep non-whitespace characters outside strings
            result+=ShortToString(ch);
           }
        }
     }

   return(result);
  }
//+------------------------------------------------------------------+
//| Find raw string value for a given section.param key              |
//| Looks for: "param":{"value":ACTUAL_VALUE,...                      |
//| Returns empty string if not found                                |
//+------------------------------------------------------------------+
string MM_ConfigManager::FindRawValue(const string section,const string param)
  {
   if(!m_loaded || StringLen(m_json)==0)
      return("");

   int searchStart=0;

//--- If section is provided, locate the section in JSON
   if(StringLen(section)>0)
     {
      string sectionPattern="\""+section+"\":{";
      int secPos=StringFind(m_json,sectionPattern,0);
      if(secPos<0)
         return("");
      searchStart=secPos+StringLen(sectionPattern);
     }

//--- Locate the parameter within the section
   string paramPattern="\""+param+"\":{";
   int paramPos=StringFind(m_json,paramPattern,searchStart);
   if(paramPos<0)
      return("");

//--- Locate "value": field inside the parameter object
   int valuePos=StringFind(m_json,"\"value\":",paramPos);
   if(valuePos<0)
      return("");

   valuePos+=8; // skip past "value":

//--- Determine value type by first character
   if(valuePos>=StringLen(m_json))
      return("");

   ushort firstChar=StringGetCharacter(m_json,valuePos);

   if(firstChar=='"')
     {
      //--- String value: extract between quotes
      valuePos++;
      int endQuote=StringFind(m_json,"\"",valuePos);
      if(endQuote<0)
         return("");
      return(StringSubstr(m_json,valuePos,endQuote-valuePos));
     }
   else if(firstChar=='t')
     {
      //--- Boolean true
      if(StringFind(m_json,"true",valuePos)==valuePos)
         return("true");
      return("");
     }
   else if(firstChar=='f')
     {
      //--- Boolean false
      if(StringFind(m_json,"false",valuePos)==valuePos)
         return("false");
      return("");
     }
   else
     {
      //--- Numeric value: extract until , or }
      int endComma=StringFind(m_json,",",valuePos);
      int endBrace=StringFind(m_json,"}",valuePos);

      int end=-1;
      if(endComma<0 && endBrace<0)
         return("");
      else if(endComma<0)
         end=endBrace;
      else if(endBrace<0)
         end=endComma;
      else
         end=MathMin(endComma,endBrace);

      if(end<=valuePos)
         return("");

      return(StringSubstr(m_json,valuePos,end-valuePos));
     }
  }
//+------------------------------------------------------------------+
//| Find value at 3 levels: section.subsection.param                 |
//| Looks for: "subsection":{..."param":{"value":VALUE... within     |
//| the "section":{...} block                                        |
//+------------------------------------------------------------------+
string MM_ConfigManager::FindRawValue3(const string section,const string subsection,const string param)
  {
   if(!m_loaded || StringLen(m_json)==0)
      return("");

//--- Locate the section
   string sectionPattern="\""+section+"\":{";
   int secPos=StringFind(m_json,sectionPattern,0);
   if(secPos<0)
      return("");
   int secStart=secPos+StringLen(sectionPattern);

//--- Locate the subsection within the section
//    Match: "subsection":{  OR  "subsection":  (then values without {})
   string subPattern="\""+subsection+"\":";
   int subPos=StringFind(m_json,subPattern,secStart);
   if(subPos<0)
      return("");
   int subValueStart=subPos+StringLen(subPattern);

//--- Check if subsection value is an object (starts with {)
   if(subValueStart<StringLen(m_json) && StringGetCharacter(m_json,subValueStart)=='{')
     {
      subValueStart++; // skip past {
     }
   else
     {
      //--- Not an object, can't have sub-params
      return("");
     }

//--- Locate the parameter within the subsection
   string paramPattern="\""+param+"\":{";
   int paramPos=StringFind(m_json,paramPattern,subValueStart);
   if(paramPos<0)
      return("");

//--- Locate "value": field inside the parameter object
   int valuePos=StringFind(m_json,"\"value\":",paramPos);
   if(valuePos<0)
      return("");

   valuePos+=8; // skip past "value:"

//--- Determine value type by first character
   if(valuePos>=StringLen(m_json))
      return("");

   ushort firstChar=StringGetCharacter(m_json,valuePos);

   if(firstChar=='"')
     {
      //--- String value
      valuePos++;
      int endQuote=StringFind(m_json,"\"",valuePos);
      if(endQuote<0) return("");
      return(StringSubstr(m_json,valuePos,endQuote-valuePos));
     }
   else if(firstChar=='t')
     {
      if(StringFind(m_json,"true",valuePos)==valuePos) return("true");
      return("");
     }
   else if(firstChar=='f')
     {
      if(StringFind(m_json,"false",valuePos)==valuePos) return("false");
      return("");
     }
   else
     {
      //--- Numeric value
      int endComma=StringFind(m_json,",",valuePos);
      int endBrace=StringFind(m_json,"}",valuePos);
      int end=-1;
      if(endComma<0 && endBrace<0) return("");
      else if(endComma<0) end=endBrace;
      else if(endBrace<0) end=endComma;
      else end=MathMin(endComma,endBrace);
      if(end<=valuePos) return("");
      return(StringSubstr(m_json,valuePos,end-valuePos));
     }
  }
//+------------------------------------------------------------------+
//| 3-level key existence check                                      |
//+------------------------------------------------------------------+
bool MM_ConfigManager::HasKey3(const string section,const string subsection,const string param)
  {
   string val=FindRawValue3(section,subsection,param);
   return(StringLen(val)>0);
  }
//+------------------------------------------------------------------+
//| 3-level getters                                                  |
//+------------------------------------------------------------------+
string MM_ConfigManager::GetString3(const string section,const string subsection,const string param,const string defVal)
  {
   string val=FindRawValue3(section,subsection,param);
   if(StringLen(val)==0) return(defVal);
   return(val);
  }
double MM_ConfigManager::GetDouble3(const string section,const string subsection,const string param,const double defVal)
  {
   string val=FindRawValue3(section,subsection,param);
   if(StringLen(val)==0) return(defVal);
   return(StringToDouble(val));
  }
int MM_ConfigManager::GetInt3(const string section,const string subsection,const string param,const int defVal)
  {
   string val=FindRawValue3(section,subsection,param);
   if(StringLen(val)==0) return(defVal);
   return((int)MathRound(StringToDouble(val)));
  }
bool MM_ConfigManager::GetBool3(const string section,const string subsection,const string param,const bool defVal)
  {
   string val=FindRawValue3(section,subsection,param);
   if(StringLen(val)==0) return(defVal);
   if(val=="true") return(true);
   if(val=="false") return(false);
   return(defVal);
  }
//+------------------------------------------------------------------+
//| Check if a key exists in the loaded config                       |
//| key format: "section.param" e.g. "general.symbols"               |
//+------------------------------------------------------------------+
bool MM_ConfigManager::HasKey(const string key)
  {
   if(!m_loaded || StringLen(key)==0)
      return(false);

   int dotPos=StringFind(key,".");
   string section,param;

   if(dotPos>=0)
     {
      section=StringSubstr(key,0,dotPos);
      param=StringSubstr(key,dotPos+1);
     }
   else
     {
      section="";
      param=key;
     }

   string val=FindRawValue(section,param);
   return(StringLen(val)>0);
  }
//+------------------------------------------------------------------+
//| Get string value for key                                         |
//+------------------------------------------------------------------+
string MM_ConfigManager::GetString(const string key,const string defVal)
  {
   if(!m_loaded)
      return(defVal);

   int dotPos=StringFind(key,".");
   string section,param;

   if(dotPos>=0)
     {
      section=StringSubstr(key,0,dotPos);
      param=StringSubstr(key,dotPos+1);
     }
   else
     {
      section="";
      param=key;
     }

   string val=FindRawValue(section,param);
   if(StringLen(val)==0)
      return(defVal);

   return(val);
  }
//+------------------------------------------------------------------+
//| Get double value for key                                         |
//+------------------------------------------------------------------+
double MM_ConfigManager::GetDouble(const string key,const double defVal)
  {
   if(!m_loaded)
      return(defVal);

   int dotPos=StringFind(key,".");
   string section,param;

   if(dotPos>=0)
     {
      section=StringSubstr(key,0,dotPos);
      param=StringSubstr(key,dotPos+1);
     }
   else
     {
      section="";
      param=key;
     }

   string val=FindRawValue(section,param);
   if(StringLen(val)==0)
      return(defVal);

   return(StringToDouble(val));
  }
//+------------------------------------------------------------------+
//| Get int value for key                                            |
//+------------------------------------------------------------------+
int MM_ConfigManager::GetInt(const string key,const int defVal)
  {
   if(!m_loaded)
      return(defVal);

   int dotPos=StringFind(key,".");
   string section,param;

   if(dotPos>=0)
     {
      section=StringSubstr(key,0,dotPos);
      param=StringSubstr(key,dotPos+1);
     }
   else
     {
      section="";
      param=key;
     }

   string val=FindRawValue(section,param);
   if(StringLen(val)==0)
      return(defVal);

   return((int)MathRound(StringToDouble(val)));
  }
//+------------------------------------------------------------------+
//| Get bool value for key                                           |
//+------------------------------------------------------------------+
bool MM_ConfigManager::GetBool(const string key,const bool defVal)
  {
   if(!m_loaded)
      return(defVal);

   int dotPos=StringFind(key,".");
   string section,param;

   if(dotPos>=0)
     {
      section=StringSubstr(key,0,dotPos);
      param=StringSubstr(key,dotPos+1);
     }
   else
     {
      section="";
      param=key;
     }

   string val=FindRawValue(section,param);
   if(StringLen(val)==0)
      return(defVal);

   if(val=="true")
      return(true);
   if(val=="false")
      return(false);

   return(defVal);
  }
//+------------------------------------------------------------------+
