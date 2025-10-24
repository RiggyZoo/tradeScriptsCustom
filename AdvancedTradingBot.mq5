//+------------------------------------------------------------------+
//|                                    AdvancedTradingBot_GridOnly   |
//|                     Всегда торгующая сетка (BUY/SELL STOP)       |
//+------------------------------------------------------------------+
#property copyright "Advanced Trading Bot"
#property version   "3.2"
#property strict

//-------------------- ВХОДНЫЕ ПАРАМЕТРЫ ----------------------------
input string TradingSymbols      = "EURUSD,GBPUSD,USDJPY";
input double LotPerSymbol        = 0.10;
input int    StopLoss            = 100;   // в пипсах
input int    TakeProfit          = 150;   // в пипсах
input int    MagicNumber         = 54321;
input int    MaxOrdersPerSymbol  = 2;     // держим ровно 2 pending на символ
input bool   UseGridAlwaysTrade  = true;  // режим сетки
input double GridStepPips        = 20;    // шаг в пипсах

//-------------------- ГЛОБАЛЬНЫЕ ----------------------------
string Symbols[];
int    SymbolsCount = 0;

//-------------------- УТИЛИТЫ ----------------------------
double PipToPointFactor(const string sym)
{
   int d = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
   return (d==5 || d==3) ? 10.0 : 1.0; // 1 pip = 10 points для 5/3 знаков
}

int CountOurPendings(const string sym)
{
   int cnt = 0;
   for(int i=0; i<OrdersTotal(); i++)
   {
      if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
      {
         if(OrderGetInteger(ORDER_MAGIC)==MagicNumber &&
            OrderGetString(ORDER_SYMBOL)==sym)
         {
            int t = (int)OrderGetInteger(ORDER_TYPE);
            if(t==ORDER_TYPE_BUY_STOP || t==ORDER_TYPE_SELL_STOP)
               cnt++;
         }
      }
   }
   return cnt;
}

void CancelOurPendings(const string sym)
{
   // удаляем только наши pending по символу
   for(int i=OrdersTotal()-1; i>=0; i--)
   {
      if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
      {
         if(OrderGetInteger(ORDER_MAGIC)==MagicNumber &&
            OrderGetString(ORDER_SYMBOL)==sym)
         {
            int t = (int)OrderGetInteger(ORDER_TYPE);
            if(t==ORDER_TYPE_BUY_STOP || t==ORDER_TYPE_SELL_STOP)
            {
               ulong ticket = (ulong)OrderGetInteger(ORDER_TICKET);
               MqlTradeRequest rq={}; MqlTradeResult rs={};
               rq.action = TRADE_ACTION_REMOVE;
               rq.order  = ticket;
               if(!OrderSend(rq, rs))
                  Print("Cancel pending error ", sym, ": ", GetLastError());
            }
         }
      }
   }
}

bool PlacePending(const string sym, ENUM_ORDER_TYPE type, double price,
                  double sl, double tp, const string comment)
{
   int digits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
   MqlTradeRequest r={}; MqlTradeResult res={};

   r.action    = TRADE_ACTION_PENDING;
   r.symbol    = sym;
   r.volume    = LotPerSymbol;
   r.type      = type;
   r.price     = NormalizeDouble(price, digits);
   r.sl        = NormalizeDouble(sl, digits);
   r.tp        = NormalizeDouble(tp, digits);
   r.deviation = 10;
   r.magic     = MagicNumber;
   r.comment   = comment;

   if(!OrderSend(r, res))
   {
      Print("OrderSend error (", comment, ") ", sym, ": ", GetLastError());
      return false;
   }
   return true;
}

void PlaceGridPair(const string sym, double stepPips)
{
   int    digits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
   double point  = SymbolInfoDouble(sym, SYMBOL_POINT);
   double factor = PipToPointFactor(sym);
   double step   = stepPips * point * factor;

   double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
   double bid = SymbolInfoDouble(sym, SYMBOL_BID);

   double buyStop  = ask + step;
   double sellStop = bid - step;

   double slBuy  = buyStop  - StopLoss  * point * factor;
   double tpBuy  = buyStop  + TakeProfit* point * factor;
   double slSell = sellStop + StopLoss  * point * factor;
   double tpSell = sellStop - TakeProfit* point * factor;

   bool ok1 = PlacePending(sym, ORDER_TYPE_BUY_STOP,  buyStop,  slBuy,  tpBuy,  "Grid BUY STOP");
   bool ok2 = PlacePending(sym, ORDER_TYPE_SELL_STOP, sellStop, slSell, tpSell, "Grid SELL STOP");

   if(ok1 || ok2)
      PrintFormat("📐 Grid placed %s | step=%.1f pips | BUY_STOP=%.0*f | SELL_STOP=%.0*f",
                  sym, stepPips, digits, buyStop, digits, sellStop);
}

void EnsureGrid(const string sym)
{
   // если наших pending меньше требуемых — переставим пару
   if(CountOurPendings(sym) < MaxOrdersPerSymbol)
   {
      CancelOurPendings(sym);
      PlaceGridPair(sym, GridStepPips);
   }
}

//-------------------- ПАРСИНГ СПИСКА СИМВОЛОВ ----------------------------
bool ParseSymbols(const string csv)
{
   string s = csv; StringTrimLeft(s); StringTrimRight(s);
   if(StringLen(s)==0) return false;

   int cnt=1;
   for(int i=0;i<StringLen(s);i++) if(StringGetCharacter(s,i)==',') cnt++;

   ArrayResize(Symbols, cnt);
   int pos=0, last=0; SymbolsCount=0;
   while(pos!=-1)
   {
      pos = StringFind(s, ",", last);
      string one = (pos==-1) ? StringSubstr(s,last) : StringSubstr(s,last,pos-last);
      StringTrimLeft(one); StringTrimRight(one);
      if(StringLen(one)>0) { Symbols[SymbolsCount++] = one; SymbolSelect(one,true); }
      last = pos+1;
   }
   return (SymbolsCount>0);
}

//-------------------- ИНИЦИАЛИЗАЦИЯ/ДЕИНИЦИАЛИЗАЦИЯ ----------------
int OnInit()
{
   if(!ParseSymbols(TradingSymbols))
   {
      Print("No symbols to trade");
      return INIT_FAILED;
   }
   Print("AdvancedTradingBot_GridOnly started. Symbols: ", SymbolsCount,
         " | Step: ", GridStepPips, " pips | Lot: ", LotPerSymbol);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   Print("AdvancedTradingBot_GridOnly stopped. Reason: ", reason);
}

//-------------------- ОСНОВНОЙ ЦИКЛ --------------------------------
void OnTick()
{
   if(!UseGridAlwaysTrade) return; // в этой версии реализован именно grid-режим

   for(int i=0;i<SymbolsCount;i++)
      EnsureGrid(Symbols[i]);
}
