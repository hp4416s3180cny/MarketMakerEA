//+------------------------------------------------------------------+
//|                                                    MarketMaker.mqh |
//|                                        Advanced Market Making EA |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024"
#property link      ""
#property version   "1.00"
//+------------------------------------------------------------------+
//| Master include header - dependency order matters                |
//+------------------------------------------------------------------+
#include "Include\MM_Constants.mqh"
#include "Include\MM_Types.mqh"
#include "Include\MM_Inputs.mqh"
#include "Include\MM_Config.mqh"
#include "Include\Utils\MM_ConfigManager.mqh"
#include "Include\Utils\MM_Logger.mqh"
#include "Include\Utils\MM_Math.mqh"
#include "Include\Core\MM_PriceManager.mqh"
#include "Include\Management\MM_MultiSymbolManager.mqh"
#include "Include\Core\MM_OrderManager.mqh"
#include "Include\Core\MM_RiskManager.mqh"
#include "Include\Execution\MM_PriceTriggerExecutor.mqh"
#include "Include\Strategies\MM_BaseStrategy.mqh"
#include "Include\Strategies\MM_MarketMakingStrategy.mqh"
#include "Include\Strategies\MM_GridStrategy.mqh"
#include "Include\Management\MM_InventoryManager.mqh"
#include "Include\Core\MM_Engine.mqh"
//+------------------------------------------------------------------+
