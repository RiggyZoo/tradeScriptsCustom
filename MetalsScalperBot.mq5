//+------------------------------------------------------------------+
//|                                           MetalsScalperBot.mq5   |
//|                        Торговый бот для металлов (Gold, Silver) |
//|                                      Стратегия: Частые сделки   |
//+------------------------------------------------------------------+
#property copyright "Trading Bot 2024"
#property link      ""
#property version   "1.00"
#property description "Скальпинговый бот для торговли металлами"
#property description "Стратегия: Частые сделки с минимальной прибылью"

//--- Входные параметры
input group "========== ТОРГУЕМЫЕ МЕТАЛЛЫ =========="
input bool     TradeGold = true;           // Торговать золото (XAUUSD)
input bool     TradeSilver = true;         // Торговать серебро (XAGUSD)
input bool     TradePlatinum = false;      // Торговать платину (XPTUSD)
input bool     TradePalladium = false;     // Торговать палладий (XPDUSD)

input group "========== ПАРАМЕТРЫ ТОРГОВЛИ =========="
input double   LotSize = 0.01;             // Размер лота
input int      MinProfitPoints = 50;      // Минимальная прибыль (в пунктах)
input int      StopLoss = 100;             // Стоп-лосс (в пунктах)
input int      TakeProfit = 150;           // Тейк-профит (в пунктах)
input int      TrailingStop = 30;          // Трейлинг стоп (0 = выкл)
input int      MaxSpread = 50;             // Максимальный спред для входа

input group "========== СКАЛЬПИНГ НАСТРОЙКИ =========="
input int      ScalpTimeframe = 5;         // Таймфрейм для скальпинга (минут)
input double   MinPriceMove = 0.5;         // Мин. движение цены для входа ($)
input int      MaxPositionsPerMetal = 1;   // Макс позиций на металл
input int      MaxTotalPositions = 3;      // Макс позиций всего
input bool     AggressiveMode = true;      // Агрессивный режим (больше сделок)

input group "========== ИНДИКАТОРЫ =========="
input int      EMA_Fast = 8;               // Быстрая EMA
input int      EMA_Slow = 21;              // Медленная EMA
input int      RSI_Period = 14;            // Период RSI
input int      RSI_Overbought = 70;        // RSI перекупленность
input int      RSI_Oversold = 30;          // RSI перепроданность
input bool     UseATR = true;              // Использовать ATR фильтр
input int      ATR_Period = 14;            // Период ATR

input group "========== УПРАВЛЕНИЕ РИСКАМИ =========="
input double   MaxDailyLoss = 100.0;       // Макс дневной убыток ($)
input double   DailyProfitTarget = 50.0;   // Дневная цель прибыли ($)
input bool     CloseAllAtProfit = false;   // Закрыть все при достижении цели
input int      MagicNumber = 77777;        // Magic Number

input group "========== ВРЕМЯ ТОРГОВЛИ =========="
input bool     TradeOnMonday = true;       // Торговать в понедельник
input bool     TradeOnTuesday = true;      // Торговать во вторник
input bool     TradeOnWednesday = true;    // Торговать в среду
input bool     TradeOnThursday = true;     // Торговать в четверг
input bool     TradeOnFriday = true;       // Торговать в пятницу
input int      StartHour = 0;              // Час начала торговли
input int      EndHour = 23;               // Час окончания торговли

//--- Глобальные переменные
struct MetalInfo
{
   string symbol;
   bool   isActive;
   int    handleEMAFast;
   int    handleEMASlow;
   int    handleRSI;
   int    handleATR;
   datetime lastTradeTime;
   double lastPrice;
};

MetalInfo metals[];
int totalMetals = 0;

double dailyProfit = 0.0;
double dailyLoss = 0.0;
datetime lastDayCheck;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   Print("========================================");
   Print("Запуск Metals Scalper Bot v1.0");
   Print("========================================");

   //--- Инициализация металлов
   ArrayResize(metals, 4);
   totalMetals = 0;

   if(TradeGold)
   {
      InitMetal(totalMetals++, "XAUUSD");
   }

   if(TradeSilver)
   {
      InitMetal(totalMetals++, "XAGUSD");
   }

   if(TradePlatinum)
   {
      InitMetal(totalMetals++, "XPTUSD");
   }

   if(TradePalladium)
   {
      InitMetal(totalMetals++, "XPDUSD");
   }

   if(totalMetals == 0)
   {
      Print("⚠️ ОШИБКА: Не выбран ни один металл для торговли!");
      return(INIT_FAILED);
   }

   ArrayResize(metals, totalMetals);

   //--- Инициализация индикаторов для каждого металла
   for(int i = 0; i < totalMetals; i++)
   {
      if(!InitIndicators(i))
      {
         Print("⚠️ Ошибка инициализации индикаторов для ", metals[i].symbol);
         return(INIT_FAILED);
      }
   }

   //--- Инициализация дневной статистики
   lastDayCheck = TimeCurrent();
   dailyProfit = 0.0;
   dailyLoss = 0.0;

   Print("✓ Инициализация завершена успешно!");
   Print("Торгуемые металлы: ", totalMetals);
   Print("Режим: ", (AggressiveMode ? "Агрессивный" : "Консервативный"));
   Print("Мин. прибыль: ", MinProfitPoints, " пунктов");
   Print("========================================");

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   Print("========================================");
   Print("Остановка Metals Scalper Bot");
   Print("Дневная прибыль: $", dailyProfit);
   Print("Дневной убыток: $", dailyLoss);
   Print("========================================");

   //--- Освобождение индикаторов
   for(int i = 0; i < totalMetals; i++)
   {
      if(metals[i].handleEMAFast != INVALID_HANDLE)
         IndicatorRelease(metals[i].handleEMAFast);
      if(metals[i].handleEMASlow != INVALID_HANDLE)
         IndicatorRelease(metals[i].handleEMASlow);
      if(metals[i].handleRSI != INVALID_HANDLE)
         IndicatorRelease(metals[i].handleRSI);
      if(metals[i].handleATR != INVALID_HANDLE)
         IndicatorRelease(metals[i].handleATR);
   }
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   //--- Проверка дневных лимитов
   CheckDailyLimits();

   //--- Проверка времени торговли
   if(!IsTradingTime())
      return;

   //--- Обработка каждого металла
   for(int i = 0; i < totalMetals; i++)
   {
      if(!metals[i].isActive)
         continue;

      string symbol = metals[i].symbol;

      //--- Управление открытыми позициями
      ManagePositions(i);

      //--- Проверка возможности открытия новой позиции
      if(CanOpenNewPosition(i))
      {
         //--- Анализ сигналов
         int signal = AnalyzeSignals(i);

         if(signal == 1) // BUY
         {
            OpenPosition(i, ORDER_TYPE_BUY);
         }
         else if(signal == -1) // SELL
         {
            OpenPosition(i, ORDER_TYPE_SELL);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Инициализация металла                                            |
//+------------------------------------------------------------------+
void InitMetal(int index, string symbolName)
{
   metals[index].symbol = symbolName;

   //--- Добавление символа в Market Watch (без проверки результата)
   SymbolSelect(symbolName, true);

   //--- Считаем что символ активен (исправление для брокеров где SymbolSelect возвращает false)
   metals[index].isActive = true;
   metals[index].lastTradeTime = 0;
   metals[index].lastPrice = 0.0;

   Print("✓ Инициализирован: ", symbolName);
}

//+------------------------------------------------------------------+
//| Инициализация индикаторов                                        |
//+------------------------------------------------------------------+
bool InitIndicators(int index)
{
   string symbol = metals[index].symbol;

   //--- EMA Fast
   metals[index].handleEMAFast = iMA(symbol, PERIOD_CURRENT, EMA_Fast, 0, MODE_EMA, PRICE_CLOSE);
   if(metals[index].handleEMAFast == INVALID_HANDLE)
   {
      Print("Ошибка создания EMA Fast для ", symbol);
      return false;
   }

   //--- EMA Slow
   metals[index].handleEMASlow = iMA(symbol, PERIOD_CURRENT, EMA_Slow, 0, MODE_EMA, PRICE_CLOSE);
   if(metals[index].handleEMASlow == INVALID_HANDLE)
   {
      Print("Ошибка создания EMA Slow для ", symbol);
      return false;
   }

   //--- RSI
   metals[index].handleRSI = iRSI(symbol, PERIOD_CURRENT, RSI_Period, PRICE_CLOSE);
   if(metals[index].handleRSI == INVALID_HANDLE)
   {
      Print("Ошибка создания RSI для ", symbol);
      return false;
   }

   //--- ATR
   if(UseATR)
   {
      metals[index].handleATR = iATR(symbol, PERIOD_CURRENT, ATR_Period);
      if(metals[index].handleATR == INVALID_HANDLE)
      {
         Print("Ошибка создания ATR для ", symbol);
         return false;
      }
   }

   return true;
}

//+------------------------------------------------------------------+
//| Анализ сигналов                                                  |
//+------------------------------------------------------------------+
int AnalyzeSignals(int metalIndex)
{
   string symbol = metals[metalIndex].symbol;

   //--- Получение данных индикаторов
   double emaFast[], emaSlow[], rsi[], atr[];
   ArraySetAsSeries(emaFast, true);
   ArraySetAsSeries(emaSlow, true);
   ArraySetAsSeries(rsi, true);
   ArraySetAsSeries(atr, true);

   if(CopyBuffer(metals[metalIndex].handleEMAFast, 0, 0, 3, emaFast) < 3)
      return 0;
   if(CopyBuffer(metals[metalIndex].handleEMASlow, 0, 0, 3, emaSlow) < 3)
      return 0;
   if(CopyBuffer(metals[metalIndex].handleRSI, 0, 0, 3, rsi) < 3)
      return 0;

   if(UseATR && CopyBuffer(metals[metalIndex].handleATR, 0, 0, 1, atr) < 1)
      return 0;

   //--- Текущие цены
   double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
   double spread = ask - bid;
   double point = SymbolInfoDouble(symbol, SYMBOL_POINT);

   //--- Проверка спреда
   if(spread > MaxSpread * point * 10)
   {
      return 0; // Спред слишком большой
   }

   //--- Проверка движения цены
   if(metals[metalIndex].lastPrice > 0)
   {
      double priceMove = MathAbs(ask - metals[metalIndex].lastPrice);
      if(priceMove < MinPriceMove)
      {
         return 0; // Недостаточное движение цены
      }
   }

   //--- ATR фильтр
   if(UseATR && atr[0] < point * 10)
   {
      return 0; // Низкая волатильность
   }

   //--- Сигнал на покупку
   bool buySignal = false;
   if(AggressiveMode)
   {
      // Агрессивный режим: EMA кроссовер + RSI
      buySignal = (emaFast[0] > emaSlow[0] &&
                   emaFast[1] <= emaSlow[1] &&
                   rsi[0] < RSI_Overbought);
   }
   else
   {
      // Консервативный режим: более строгие условия
      buySignal = (emaFast[0] > emaSlow[0] &&
                   emaFast[1] <= emaSlow[1] &&
                   rsi[0] < 50 &&
                   rsi[0] > RSI_Oversold);
   }

   //--- Сигнал на продажу
   bool sellSignal = false;
   if(AggressiveMode)
   {
      sellSignal = (emaFast[0] < emaSlow[0] &&
                    emaFast[1] >= emaSlow[1] &&
                    rsi[0] > RSI_Oversold);
   }
   else
   {
      sellSignal = (emaFast[0] < emaSlow[0] &&
                    emaFast[1] >= emaSlow[1] &&
                    rsi[0] > 50 &&
                    rsi[0] < RSI_Overbought);
   }

   //--- Дополнительная проверка для скальпинга
   if(buySignal || sellSignal)
   {
      // Проверка времени с последней сделки
      datetime currentTime = TimeCurrent();
      if(currentTime - metals[metalIndex].lastTradeTime < ScalpTimeframe * 60)
      {
         return 0; // Слишком рано для новой сделки
      }
   }

   if(buySignal)
      return 1;
   else if(sellSignal)
      return -1;
   else
      return 0;
}

//+------------------------------------------------------------------+
//| Открытие позиции                                                 |
//+------------------------------------------------------------------+
void OpenPosition(int metalIndex, ENUM_ORDER_TYPE orderType)
{
   string symbol = metals[metalIndex].symbol;

   double price = (orderType == ORDER_TYPE_BUY) ?
                  SymbolInfoDouble(symbol, SYMBOL_ASK) :
                  SymbolInfoDouble(symbol, SYMBOL_BID);

   double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
   double tickSize = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);

   //--- Расчет SL и TP
   double sl = 0, tp = 0;

   if(orderType == ORDER_TYPE_BUY)
   {
      sl = price - StopLoss * point * 10;
      tp = price + TakeProfit * point * 10;
   }
   else
   {
      sl = price + StopLoss * point * 10;
      tp = price - TakeProfit * point * 10;
   }

   //--- Нормализация цен
   sl = NormalizeDouble(sl, (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS));
   tp = NormalizeDouble(tp, (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS));

   //--- Подготовка запроса
   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   request.action = TRADE_ACTION_DEAL;
   request.symbol = symbol;
   request.volume = LotSize;
   request.type = orderType;
   request.price = price;
   request.sl = sl;
   request.tp = tp;
   request.deviation = 10;
   request.magic = MagicNumber;
   request.comment = "MetalsScalper";
   request.type_filling = ORDER_FILLING_IOC;

   //--- Отправка ордера
   if(OrderSend(request, result))
   {
      if(result.retcode == TRADE_RETCODE_DONE || result.retcode == TRADE_RETCODE_PLACED)
      {
         string direction = (orderType == ORDER_TYPE_BUY) ? "BUY" : "SELL";
         Print("✓ Открыта позиция ", direction, " ", symbol, " @ ", price,
               " | SL: ", sl, " | TP: ", tp);

         metals[metalIndex].lastTradeTime = TimeCurrent();
         metals[metalIndex].lastPrice = price;
      }
      else
      {
         Print("⚠️ Ошибка открытия позиции ", symbol, ": ", result.retcode, " - ", result.comment);
      }
   }
   else
   {
      Print("⚠️ Ошибка отправки ордера ", symbol, ": ", GetLastError());
   }
}

//+------------------------------------------------------------------+
//| Управление позициями                                             |
//+------------------------------------------------------------------+
void ManagePositions(int metalIndex)
{
   string symbol = metals[metalIndex].symbol;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0)
         continue;

      if(PositionGetString(POSITION_SYMBOL) != symbol)
         continue;

      if(PositionGetInteger(POSITION_MAGIC) != MagicNumber)
         continue;

      //--- Проверка минимальной прибыли для закрытия
      double profit = PositionGetDouble(POSITION_PROFIT);
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double currentPrice = PositionGetDouble(POSITION_PRICE_CURRENT);
      double point = SymbolInfoDouble(symbol, SYMBOL_POINT);

      ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);

      double profitPoints = 0;
      if(posType == POSITION_TYPE_BUY)
         profitPoints = (currentPrice - openPrice) / (point * 10);
      else
         profitPoints = (openPrice - currentPrice) / (point * 10);

      //--- Закрытие при достижении минимальной прибыли
      if(profitPoints >= MinProfitPoints && profit > 0)
      {
         ClosePosition(ticket, symbol);
         continue;
      }

      //--- Трейлинг стоп
      if(TrailingStop > 0 && profit > 0)
      {
         UpdateTrailingStop(ticket, symbol, metalIndex);
      }
   }
}

//+------------------------------------------------------------------+
//| Обновление трейлинг стопа                                        |
//+------------------------------------------------------------------+
void UpdateTrailingStop(ulong ticket, string symbol, int metalIndex)
{
   double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
   double currentPrice = PositionGetDouble(POSITION_PRICE_CURRENT);
   double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
   double currentSL = PositionGetDouble(POSITION_SL);

   ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);

   double newSL = 0;
   bool needUpdate = false;

   if(posType == POSITION_TYPE_BUY)
   {
      newSL = currentPrice - TrailingStop * point * 10;
      if(newSL > currentSL && newSL > openPrice)
         needUpdate = true;
   }
   else
   {
      newSL = currentPrice + TrailingStop * point * 10;
      if(newSL < currentSL && newSL < openPrice)
         needUpdate = true;
   }

   if(needUpdate)
   {
      newSL = NormalizeDouble(newSL, (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS));

      MqlTradeRequest request = {};
      MqlTradeResult result = {};

      request.action = TRADE_ACTION_SLTP;
      request.position = ticket;
      request.symbol = symbol;
      request.sl = newSL;
      request.tp = PositionGetDouble(POSITION_TP);

      if(OrderSend(request, result))
      {
         if(result.retcode == TRADE_RETCODE_DONE)
         {
            Print("✓ Трейлинг стоп обновлен для ", symbol, " → SL: ", newSL);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Закрытие позиции                                                 |
//+------------------------------------------------------------------+
void ClosePosition(ulong ticket, string symbol)
{
   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   request.action = TRADE_ACTION_DEAL;
   request.position = ticket;
   request.symbol = symbol;
   request.volume = PositionGetDouble(POSITION_VOLUME);
   request.type = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
   request.price = (request.type == ORDER_TYPE_SELL) ? SymbolInfoDouble(symbol, SYMBOL_BID) : SymbolInfoDouble(symbol, SYMBOL_ASK);
   request.deviation = 10;
   request.magic = MagicNumber;

   if(OrderSend(request, result))
   {
      if(result.retcode == TRADE_RETCODE_DONE)
      {
         double profit = PositionGetDouble(POSITION_PROFIT);
         Print("✓ Закрыта позиция ", symbol, " | Прибыль: $", profit);

         if(profit > 0)
            dailyProfit += profit;
         else
            dailyLoss += MathAbs(profit);
      }
   }
}

//+------------------------------------------------------------------+
//| Проверка возможности открытия новой позиции                      |
//+------------------------------------------------------------------+
bool CanOpenNewPosition(int metalIndex)
{
   string symbol = metals[metalIndex].symbol;

   //--- Подсчет текущих позиций
   int positionsForThisMetal = 0;
   int totalPositions = 0;

   for(int i = 0; i < PositionsTotal(); i++)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0)
         continue;

      if(PositionGetInteger(POSITION_MAGIC) != MagicNumber)
         continue;

      totalPositions++;

      if(PositionGetString(POSITION_SYMBOL) == symbol)
         positionsForThisMetal++;
   }

   //--- Проверка лимитов
   if(positionsForThisMetal >= MaxPositionsPerMetal)
      return false;

   if(totalPositions >= MaxTotalPositions)
      return false;

   return true;
}

//+------------------------------------------------------------------+
//| Проверка времени торговли                                        |
//+------------------------------------------------------------------+
bool IsTradingTime()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);

   //--- Проверка дня недели
   switch(dt.day_of_week)
   {
      case 1: if(!TradeOnMonday) return false; break;
      case 2: if(!TradeOnTuesday) return false; break;
      case 3: if(!TradeOnWednesday) return false; break;
      case 4: if(!TradeOnThursday) return false; break;
      case 5: if(!TradeOnFriday) return false; break;
      default: return false; // Выходные
   }

   //--- Проверка часов
   if(dt.hour < StartHour || dt.hour >= EndHour)
      return false;

   return true;
}

//+------------------------------------------------------------------+
//| Проверка дневных лимитов                                         |
//+------------------------------------------------------------------+
void CheckDailyLimits()
{
   MqlDateTime dtNow, dtLast;
   TimeToStruct(TimeCurrent(), dtNow);
   TimeToStruct(lastDayCheck, dtLast);

   //--- Сброс счетчиков в новый день
   if(dtNow.day != dtLast.day)
   {
      Print("📊 Дневная статистика:");
      Print("Прибыль: $", dailyProfit);
      Print("Убыток: $", dailyLoss);
      Print("Чистый результат: $", (dailyProfit - dailyLoss));

      dailyProfit = 0.0;
      dailyLoss = 0.0;
      lastDayCheck = TimeCurrent();
   }

   //--- Проверка достижения дневной цели
   if(CloseAllAtProfit && dailyProfit >= DailyProfitTarget)
   {
      Print("🎯 Дневная цель достигнута! Закрываем все позиции.");
      CloseAllPositions();
   }

   //--- Проверка превышения дневного убытка
   if(dailyLoss >= MaxDailyLoss)
   {
      Print("⛔ Превышен дневной лимит убытков! Закрываем все позиции.");
      CloseAllPositions();
   }
}

//+------------------------------------------------------------------+
//| Закрытие всех позиций                                            |
//+------------------------------------------------------------------+
void CloseAllPositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0)
         continue;

      if(PositionGetInteger(POSITION_MAGIC) != MagicNumber)
         continue;

      string symbol = PositionGetString(POSITION_SYMBOL);
      ClosePosition(ticket, symbol);
   }
}
//+------------------------------------------------------------------+
