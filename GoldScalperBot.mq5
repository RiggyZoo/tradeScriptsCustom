//+------------------------------------------------------------------+
//|                                            GoldScalperBot.mq5    |
//|                     Специализированный бот только для золота     |
//|                          Простой и эффективный скальпинг         |
//+------------------------------------------------------------------+
#property copyright "Gold Scalper 2024"
#property version   "1.00"
#property description "Торгует только XAUUSD с минимальной прибылью"

//--- ВХОДНЫЕ ПАРАМЕТРЫ
input group "========== ТОРГОВЛЯ =========="
input double   LotSize = 0.01;                       // Размер лота
input int      MinProfitPoints = 50;                // Мин прибыль (пунктов)
input int      StopLoss = 100;                      // Стоп-лосс (пунктов)
input int      TakeProfit = 150;                    // Тейк-профит (пунктов)
input int      TrailingStop = 30;                   // Трейлинг стоп (0=выкл)
input int      MaxPositions = 1;                    // Макс позиций одновременно

input group "========== СТРАТЕГИЯ =========="
input bool     AggressiveMode = true;               // Агрессивный режим
input int      EMA_Fast = 8;                        // Быстрая EMA
input int      EMA_Slow = 21;                       // Медленная EMA
input int      RSI_Period = 14;                     // Период RSI
input int      RSI_Overbought = 70;                 // Перекупленность
input int      RSI_Oversold = 30;                   // Перепроданность
input int      MinBarsInterval = 3;                 // Мин баров между сделками

input group "========== ФИЛЬТРЫ =========="
input int      MaxSpread = 50;                      // Макс спред (пунктов)
input double   MinPriceMove = 0.5;                  // Мин движение цены ($)
input bool     UseATR = true;                       // Использовать ATR
input int      ATR_Period = 14;                     // Период ATR

input group "========== РИСК-МЕНЕДЖМЕНТ =========="
input double   MaxDailyLoss = 100.0;                // Макс дневной убыток ($)
input double   DailyProfitTarget = 50.0;            // Дневная цель ($)
input bool     StopAtProfit = false;                // Остановить при цели
input int      MagicNumber = 99999;                 // Magic Number

input group "========== ВРЕМЯ ТОРГОВЛИ =========="
input int      StartHour = 0;                       // Час начала
input int      EndHour = 23;                        // Час окончания
input bool     TradeMonday = true;                  // Понедельник
input bool     TradeTuesday = true;                 // Вторник
input bool     TradeWednesday = true;               // Среда
input bool     TradeThursday = true;                // Четверг
input bool     TradeFriday = true;                  // Пятница

//--- Глобальные переменные
int handleEMAFast = INVALID_HANDLE;
int handleEMASlow = INVALID_HANDLE;
int handleRSI = INVALID_HANDLE;
int handleATR = INVALID_HANDLE;

double dailyProfit = 0.0;
double dailyLoss = 0.0;
datetime lastDayCheck;
datetime lastTradeTime = 0;
double lastTradePrice = 0.0;
bool tradingEnabled = true;
bool useATRLocal = true;  // Локальная копия для изменения

string SYMBOL = "XAUUSD";

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   Print("================================================");
   Print("🥇 Запуск Gold Scalper Bot v1.0");
   Print("================================================");

   //--- Добавление золота в Market Watch
   if(!SymbolSelect(SYMBOL, true))
   {
      Print("⚠️ Попытка добавить ", SYMBOL, " в Market Watch...");
      SymbolSelect(SYMBOL, true);
   }

   //--- Проверка доступности символа
   if(!SymbolInfoInteger(SYMBOL, SYMBOL_SELECT))
   {
      Print("❌ ОШИБКА: ", SYMBOL, " недоступен!");
      Print("Проверьте:");
      Print("1. Символ есть у вашего брокера");
      Print("2. Добавьте вручную: Ctrl+U → Metals → XAUUSD");
      return INIT_FAILED;
   }

   //--- Инициализация индикаторов
   handleEMAFast = iMA(SYMBOL, PERIOD_CURRENT, EMA_Fast, 0, MODE_EMA, PRICE_CLOSE);
   if(handleEMAFast == INVALID_HANDLE)
   {
      Print("❌ Ошибка создания EMA Fast");
      return INIT_FAILED;
   }

   handleEMASlow = iMA(SYMBOL, PERIOD_CURRENT, EMA_Slow, 0, MODE_EMA, PRICE_CLOSE);
   if(handleEMASlow == INVALID_HANDLE)
   {
      Print("❌ Ошибка создания EMA Slow");
      return INIT_FAILED;
   }

   handleRSI = iRSI(SYMBOL, PERIOD_CURRENT, RSI_Period, PRICE_CLOSE);
   if(handleRSI == INVALID_HANDLE)
   {
      Print("❌ Ошибка создания RSI");
      return INIT_FAILED;
   }

   useATRLocal = UseATR;  // Копируем значение
   if(useATRLocal)
   {
      handleATR = iATR(SYMBOL, PERIOD_CURRENT, ATR_Period);
      if(handleATR == INVALID_HANDLE)
      {
         Print("⚠️ Ошибка создания ATR (продолжаем без него)");
         useATRLocal = false;  // Меняем локальную переменную
      }
   }

   //--- Инициализация дневной статистики
   lastDayCheck = TimeCurrent();
   dailyProfit = 0.0;
   dailyLoss = 0.0;
   tradingEnabled = true;

   //--- Информация о запуске
   Print("✓ Символ: ", SYMBOL);
   Print("✓ Режим: ", (AggressiveMode ? "Агрессивный 🔥" : "Консервативный 🛡️"));
   Print("✓ Лот: ", LotSize);
   Print("✓ Мин прибыль: ", MinProfitPoints, " пунктов ($", (MinProfitPoints * 0.1), ")");
   Print("✓ SL: ", StopLoss, " / TP: ", TakeProfit);
   Print("✓ Дневной лимит убытка: $", MaxDailyLoss);
   Print("================================================");
   Print("🚀 БОТ ГОТОВ К РАБОТЕ!");
   Print("================================================");

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   Print("================================================");
   Print("Остановка Gold Scalper Bot");
   Print("Дневная прибыль: $", DoubleToString(dailyProfit, 2));
   Print("Дневной убыток: $", DoubleToString(dailyLoss, 2));
   Print("Чистый результат: $", DoubleToString(dailyProfit - dailyLoss, 2));
   Print("================================================");

   //--- Освобождение индикаторов
   if(handleEMAFast != INVALID_HANDLE)
      IndicatorRelease(handleEMAFast);
   if(handleEMASlow != INVALID_HANDLE)
      IndicatorRelease(handleEMASlow);
   if(handleRSI != INVALID_HANDLE)
      IndicatorRelease(handleRSI);
   if(handleATR != INVALID_HANDLE)
      IndicatorRelease(handleATR);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   //--- Проверка дневных лимитов
   CheckDailyLimits();

   if(!tradingEnabled)
      return;

   //--- Проверка времени торговли
   if(!IsTradingTime())
      return;

   //--- Управление позициями
   ManagePositions();

   //--- Проверка возможности открытия новой позиции
   if(!CanOpenPosition())
      return;

   //--- Анализ сигналов
   int signal = AnalyzeSignals();

   if(signal == 1) // BUY
   {
      OpenPosition(ORDER_TYPE_BUY);
   }
   else if(signal == -1) // SELL
   {
      OpenPosition(ORDER_TYPE_SELL);
   }
}

//+------------------------------------------------------------------+
//| Анализ сигналов                                                  |
//+------------------------------------------------------------------+
int AnalyzeSignals()
{
   //--- Получение данных индикаторов
   double emaFast[], emaSlow[], rsi[], atr[];
   ArraySetAsSeries(emaFast, true);
   ArraySetAsSeries(emaSlow, true);
   ArraySetAsSeries(rsi, true);
   ArraySetAsSeries(atr, true);

   if(CopyBuffer(handleEMAFast, 0, 0, 3, emaFast) < 3)
      return 0;
   if(CopyBuffer(handleEMASlow, 0, 0, 3, emaSlow) < 3)
      return 0;
   if(CopyBuffer(handleRSI, 0, 0, 3, rsi) < 3)
      return 0;

   if(useATRLocal && CopyBuffer(handleATR, 0, 0, 1, atr) < 1)
      return 0;

   //--- Текущие цены
   double ask = SymbolInfoDouble(SYMBOL, SYMBOL_ASK);
   double bid = SymbolInfoDouble(SYMBOL, SYMBOL_BID);
   double spread = ask - bid;
   double point = SymbolInfoDouble(SYMBOL, SYMBOL_POINT);

   //--- Проверка спреда
   if(spread > MaxSpread * point * 10)
   {
      return 0; // Спред слишком большой
   }

   //--- Проверка движения цены
   if(lastTradePrice > 0)
   {
      double priceMove = MathAbs(ask - lastTradePrice);
      if(priceMove < MinPriceMove)
      {
         return 0; // Недостаточное движение
      }
   }

   //--- ATR фильтр (волатильность)
   if(useATRLocal && atr[0] < point * 10)
   {
      return 0; // Низкая волатильность
   }

   //--- Проверка времени с последней сделки
   if(lastTradeTime > 0)
   {
      MqlRates rates[];
      ArraySetAsSeries(rates, true);
      if(CopyRates(SYMBOL, PERIOD_CURRENT, 0, MinBarsInterval + 1, rates) >= MinBarsInterval + 1)
      {
         int barsSince = 0;
         for(int i = 0; i < ArraySize(rates); i++)
         {
            if(rates[i].time > lastTradeTime)
               barsSince++;
            else
               break;
         }

         if(barsSince < MinBarsInterval)
            return 0; // Слишком рано
      }
   }

   //--- Торговые сигналы
   bool buySignal = false;
   bool sellSignal = false;

   if(AggressiveMode)
   {
      // Агрессивный: EMA кроссовер + RSI фильтр
      buySignal = (emaFast[0] > emaSlow[0] &&
                   emaFast[1] <= emaSlow[1] &&
                   rsi[0] < RSI_Overbought);

      sellSignal = (emaFast[0] < emaSlow[0] &&
                    emaFast[1] >= emaSlow[1] &&
                    rsi[0] > RSI_Oversold);
   }
   else
   {
      // Консервативный: строгие условия
      buySignal = (emaFast[0] > emaSlow[0] &&
                   emaFast[1] <= emaSlow[1] &&
                   rsi[0] < 50 &&
                   rsi[0] > RSI_Oversold + 5);

      sellSignal = (emaFast[0] < emaSlow[0] &&
                    emaFast[1] >= emaSlow[1] &&
                    rsi[0] > 50 &&
                    rsi[0] < RSI_Overbought - 5);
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
void OpenPosition(ENUM_ORDER_TYPE orderType)
{
   double price = (orderType == ORDER_TYPE_BUY) ?
                  SymbolInfoDouble(SYMBOL, SYMBOL_ASK) :
                  SymbolInfoDouble(SYMBOL, SYMBOL_BID);

   double point = SymbolInfoDouble(SYMBOL, SYMBOL_POINT);
   int digits = (int)SymbolInfoInteger(SYMBOL, SYMBOL_DIGITS);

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

   sl = NormalizeDouble(sl, digits);
   tp = NormalizeDouble(tp, digits);

   //--- Подготовка запроса
   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   request.action = TRADE_ACTION_DEAL;
   request.symbol = SYMBOL;
   request.volume = LotSize;
   request.type = orderType;
   request.price = price;
   request.sl = sl;
   request.tp = tp;
   request.deviation = 10;
   request.magic = MagicNumber;
   request.comment = "GoldScalper";
   request.type_filling = ORDER_FILLING_IOC;

   //--- Отправка ордера
   if(OrderSend(request, result))
   {
      if(result.retcode == TRADE_RETCODE_DONE || result.retcode == TRADE_RETCODE_PLACED)
      {
         string direction = (orderType == ORDER_TYPE_BUY) ? "BUY 📈" : "SELL 📉";
         Print("✅ ", direction, " GOLD @ ", DoubleToString(price, digits),
               " | SL: ", DoubleToString(sl, digits),
               " | TP: ", DoubleToString(tp, digits));

         lastTradeTime = TimeCurrent();
         lastTradePrice = price;
      }
      else
      {
         Print("⚠️ Ошибка открытия: ", result.retcode, " - ", result.comment);
      }
   }
   else
   {
      Print("⚠️ OrderSend failed: ", GetLastError());
   }
}

//+------------------------------------------------------------------+
//| Управление позициями                                             |
//+------------------------------------------------------------------+
void ManagePositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0)
         continue;

      if(PositionGetString(POSITION_SYMBOL) != SYMBOL)
         continue;

      if(PositionGetInteger(POSITION_MAGIC) != MagicNumber)
         continue;

      double profit = PositionGetDouble(POSITION_PROFIT);
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double currentPrice = PositionGetDouble(POSITION_PRICE_CURRENT);
      double point = SymbolInfoDouble(SYMBOL, SYMBOL_POINT);

      ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);

      //--- Расчет прибыли в пунктах
      double profitPoints = 0;
      if(posType == POSITION_TYPE_BUY)
         profitPoints = (currentPrice - openPrice) / (point * 10);
      else
         profitPoints = (openPrice - currentPrice) / (point * 10);

      //--- Закрытие при достижении минимальной прибыли
      if(profitPoints >= MinProfitPoints && profit > 0)
      {
         ClosePosition(ticket, "MinProfit");
         continue;
      }

      //--- Трейлинг стоп
      if(TrailingStop > 0 && profit > 0)
      {
         UpdateTrailingStop(ticket);
      }
   }
}

//+------------------------------------------------------------------+
//| Обновление трейлинг стопа                                        |
//+------------------------------------------------------------------+
void UpdateTrailingStop(ulong ticket)
{
   double point = SymbolInfoDouble(SYMBOL, SYMBOL_POINT);
   int digits = (int)SymbolInfoInteger(SYMBOL, SYMBOL_DIGITS);

   double currentPrice = PositionGetDouble(POSITION_PRICE_CURRENT);
   double currentSL = PositionGetDouble(POSITION_SL);
   double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);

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
      if((currentSL == 0 || newSL < currentSL) && newSL < openPrice)
         needUpdate = true;
   }

   if(needUpdate)
   {
      newSL = NormalizeDouble(newSL, digits);

      MqlTradeRequest request = {};
      MqlTradeResult result = {};

      request.action = TRADE_ACTION_SLTP;
      request.position = ticket;
      request.symbol = SYMBOL;
      request.sl = newSL;
      request.tp = PositionGetDouble(POSITION_TP);

      if(OrderSend(request, result))
      {
         if(result.retcode == TRADE_RETCODE_DONE)
         {
            Print("✓ Трейлинг стоп: SL → ", DoubleToString(newSL, digits));
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Закрытие позиции                                                 |
//+------------------------------------------------------------------+
void ClosePosition(ulong ticket, string reason)
{
   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   double profit = PositionGetDouble(POSITION_PROFIT);

   request.action = TRADE_ACTION_DEAL;
   request.position = ticket;
   request.symbol = SYMBOL;
   request.volume = PositionGetDouble(POSITION_VOLUME);
   request.type = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
   request.price = (request.type == ORDER_TYPE_SELL) ?
                   SymbolInfoDouble(SYMBOL, SYMBOL_BID) :
                   SymbolInfoDouble(SYMBOL, SYMBOL_ASK);
   request.deviation = 10;
   request.magic = MagicNumber;

   if(OrderSend(request, result))
   {
      if(result.retcode == TRADE_RETCODE_DONE)
      {
         string emoji = (profit > 0) ? "💰" : "❌";
         Print(emoji, " Закрыта (", reason, ") | Прибыль: $", DoubleToString(profit, 2));

         if(profit > 0)
            dailyProfit += profit;
         else
            dailyLoss += MathAbs(profit);
      }
   }
}

//+------------------------------------------------------------------+
//| Проверка возможности открытия позиции                            |
//+------------------------------------------------------------------+
bool CanOpenPosition()
{
   int count = 0;

   for(int i = 0; i < PositionsTotal(); i++)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0)
         continue;

      if(PositionGetString(POSITION_SYMBOL) != SYMBOL)
         continue;

      if(PositionGetInteger(POSITION_MAGIC) != MagicNumber)
         continue;

      count++;
   }

   return (count < MaxPositions);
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
      case 1: if(!TradeMonday) return false; break;
      case 2: if(!TradeTuesday) return false; break;
      case 3: if(!TradeWednesday) return false; break;
      case 4: if(!TradeThursday) return false; break;
      case 5: if(!TradeFriday) return false; break;
      default: return false;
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

   //--- Новый день
   if(dtNow.day != dtLast.day)
   {
      Print("📊 Статистика за ", TimeToString(lastDayCheck, TIME_DATE), ":");
      Print("   💰 Прибыль: $", DoubleToString(dailyProfit, 2));
      Print("   ❌ Убыток: $", DoubleToString(dailyLoss, 2));
      Print("   📈 Чистая: $", DoubleToString(dailyProfit - dailyLoss, 2));

      dailyProfit = 0.0;
      dailyLoss = 0.0;
      lastDayCheck = TimeCurrent();
      tradingEnabled = true;
   }

   //--- Проверка лимита убытков
   if(dailyLoss >= MaxDailyLoss)
   {
      if(tradingEnabled)
      {
         Print("⛔ СТОП! Дневной лимит убытков: $", DoubleToString(dailyLoss, 2));
         CloseAllPositions("DailyLossLimit");
         tradingEnabled = false;
      }
   }

   //--- Проверка цели
   if(StopAtProfit && dailyProfit >= DailyProfitTarget)
   {
      if(tradingEnabled)
      {
         Print("🎯 Дневная цель достигнута: $", DoubleToString(dailyProfit, 2));
         CloseAllPositions("DailyTarget");
         tradingEnabled = false;
      }
   }
}

//+------------------------------------------------------------------+
//| Закрытие всех позиций                                            |
//+------------------------------------------------------------------+
void CloseAllPositions(string reason)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0)
         continue;

      if(PositionGetString(POSITION_SYMBOL) != SYMBOL)
         continue;

      if(PositionGetInteger(POSITION_MAGIC) != MagicNumber)
         continue;

      ClosePosition(ticket, reason);
   }
}
//+------------------------------------------------------------------+
