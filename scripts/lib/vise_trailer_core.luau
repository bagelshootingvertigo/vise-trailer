--!strict
-- vise_trailer_core: the parts of the trailer mod that need no game.
-- Catalog, the saved list of owned trailers, where a delivery goes, which trailers to bring
-- into the world or take out of it, and the rows of the menus. vise_trailer.luau does the
-- game side; tests/core_test.luau tests this file offline.

local Core = {}

Core.VERSION = "0.4.4"
Core.SAVE_VERSION = 1
Core.MAX_OWNED = 10 -- the owned list must fit one list menu (12 rows) with room for "back"
Core.MAX_ROWS = 12 -- the game's list menu, as list_menu_helpers allows it
Core.MAX_NAME_BYTES = 40

export type CatalogEntry = {
    model: string, -- model name, for the log
    hash: string, -- 64-bit model hash as "0x%016X" (what natives take)
    name: string, -- shown in the menu
    price: number,
}

export type Trailer = {
    id: number,
    hash: string,
    name: string,
    x: number,
    y: number,
    z: number,
    heading: number, -- radians, like the game's entity headings
}

-- Trailer models of title 1.0.2.1. Hashes are the game's 64-bit model hashes
-- (MurmurHash3 x64 low half of the lower-case name), the same as vise-menu's catalog.
Core.CATALOG = {
    { model = "trailersmall", hash = "0x7D26ACDBD3BCB481", name = "Kleiner Anhänger", price = 15000 },
    { model = "trailermotorbike", hash = "0xDDAEB6DEB3F0CBDA", name = "Motorradanhänger", price = 25000 },
    { model = "trailerboats1", hash = "0xC6046E50D9AAB079", name = "Bootsanhänger", price = 35000 },
    { model = "trailersmoker", hash = "0xFD51227D82ADB62F", name = "Grillanhänger", price = 45000 },
    { model = "trailerfood", hash = "0xC7D11853C8F8DDBD", name = "Imbissanhänger", price = 60000 },
    { model = "trailerlivestock", hash = "0x590D9A862B150F3B", name = "Viehanhänger", price = 70000 },
    { model = "trailerbox", hash = "0x8AB3B730A31FA764", name = "Kofferauflieger", price = 80000 },
    { model = "trailergooseneck", hash = "0x524EE43F28963650", name = "Schwanenhalsanhänger", price = 90000 },
    { model = "trailertip", hash = "0x8FFF5E427EB5B1CE", name = "Kippauflieger", price = 95000 },
    { model = "trailerfuel", hash = "0x4B07DB8965F39AB4", name = "Tankauflieger", price = 100000 },
    { model = "trailercar", hash = "0x1AE7FB9402B19C09", name = "Autotransporter", price = 120000 },
} :: { CatalogEntry }

-- ------------------------------------------------------------------ languages

-- Every word the player sees, per language. The game's language picks one (Core.set_language);
-- languages without a table here (Russian, Korean, Japanese, Chinese) get English, because the
-- game's font in VISE's UI kit has only Latin letters for sure.
type Lang = { s: { [string]: string }, names: { [string]: string }, thousands: string, decimal: string }
local MODELS = { "trailersmall", "trailermotorbike", "trailerboats1", "trailersmoker", "trailerfood",
    "trailerlivestock", "trailerbox", "trailergooseneck", "trailertip", "trailerfuel", "trailercar" }
local function names(list: { string }): { [string]: string }
    local t = {}
    for i, m in MODELS do
        t[m] = list[i]
    end
    return t
end

Core.LANGS = {
    de = {
        thousands = ".", decimal = ",",
        s = {
            app = "Trailer Hoes", main_sub = "Kaufen, liefern, verwalten", buy = "Trailer kaufen",
            models = "%d Modelle", mine = "Meine Trailer", mine_n = "Meine Trailer (%d)", close = "Schließen",
            back = "Zurück", shop_sub = "Lieferung zu dir · %d/%d belegt", owned_sub = "%d von %d, nächster zuerst",
            deliver = "Zu mir liefern", sell = "Verkaufen", route = "Auf GPS markieren", gps_marked = "%s auf dem GPS markiert.", too_near = "%s steht nur %s entfernt. Für eine neue Lieferung musst du mindestens %s weg sein.", away = "%s entfernt", keep = "Nein, behalten",
            sell_yes = "Ja, %s verkaufen", sell_q = "Verkaufen?", gone = "%s #%d ist dann weg.",
            arrived = "%s ist da.", coming = "%s wird geliefert.", sold = "%s verkauft.", sell_for = "Ja, für %s verkaufen", sold_paid = "%s verkauft, %s aufs Konto.", sold_cash = "%s verkauft, %s als Bargeld (das Konto nahm es nicht).", refunding = "Geld wird gutgeschrieben …", refund_failed = "Gutschrift ging nicht durch: %s nicht verkauft.", account_full = "Dein Konto ist voll (Limit %s): %s nicht verkauft.",
            failed = "Lieferung fehlgeschlagen. Details in vise.log.",
            menu_failed = "Das Menü ließ sich nicht öffnen. Details in vise.log.",
            none_owned = "Du hast noch keinen Trailer.", full = "Du hast schon %d Trailer. Verkaufe erst einen.",
            no_space = "Hier ist kein freier Platz. Geh auf eine freie Fläche oder an eine Straße.",
            no_cash = "Nicht genug Geld auf dem Konto, nichts gekauft.", paying = "Bezahlung läuft …",
            pay_failed = "Bezahlung ging nicht durch, nichts gekauft. Braucht VISE 0.5.0 und das Plugin vise-trailer-cash.",
            no_wallet = "Dein Kontostand ist gerade nicht lesbar, nichts gekauft.",
            storage = "Lager", storage_sub = "%d von %d Taschenplätzen belegt", bag_put = "Tasche lagern", bag_take = "Tasche %d nehmen", bag_take_v = "Tasche nehmen (%s)", storage_empty = "Das Lager ist leer", bag_goods = "%d Waren", no_bag = "Du trägst keine Tasche.", storage_full = "Das Lager ist voll.", hands_full = "Du trägst schon zwei Taschen.", bag_stored = "Tasche eingelagert.", bag_taken = "Tasche genommen.", bag_failed = "Das Spiel hat die Tasche nicht bewegt.", storage_far = "Geh näher an den Anhänger.", storage_none = "Dieser Anhänger hat kein Lager.",
            trader_prompt = "Trailer kaufen",
            not_now = "Lieferung gerade nicht möglich.", generic = "Anhänger",
        },
        names = names({ "Kleiner Anhänger", "Motorradanhänger", "Bootsanhänger", "Grillanhänger", "Imbissanhänger",
            "Viehanhänger", "Kofferauflieger", "Schwanenhalsanhänger", "Kippauflieger", "Tankauflieger",
            "Autotransporter" }),
    },
    en = {
        thousands = ",", decimal = ".",
        s = {
            app = "Trailer Hoes", main_sub = "Buy, deliver, manage", buy = "Buy a trailer",
            models = "%d models", mine = "My trailers", mine_n = "My trailers (%d)", close = "Close",
            back = "Back", shop_sub = "Delivered to you · %d/%d in use", owned_sub = "%d of %d, nearest first",
            deliver = "Deliver to me", sell = "Sell", route = "Mark on GPS", gps_marked = "%s marked on the GPS.", too_near = "%s is only %s away. To have it delivered again, be at least %s away.", away = "%s away", keep = "No, keep it",
            sell_yes = "Yes, sell %s", sell_q = "Sell?", gone = "%s #%d will be gone.",
            arrived = "%s has arrived.", coming = "%s is on its way.", sold = "%s sold.", sell_for = "Yes, sell for %s", sold_paid = "%s sold, %s to your account.", sold_cash = "%s sold, %s as cash (the account would not take it).", refunding = "Paying you back …", refund_failed = "The money did not come through: %s not sold.", account_full = "Your account is full (limit %s): %s not sold.",
            failed = "Delivery failed. Details in vise.log.",
            menu_failed = "The menu could not open. Details in vise.log.",
            none_owned = "You don't own a trailer yet.", full = "You already have %d trailers. Sell one first.",
            no_space = "No free space here. Move to an open area or a road.",
            no_cash = "Not enough money in your account, nothing bought.", paying = "Paying …",
            pay_failed = "The payment did not go through, nothing bought. It needs VISE 0.5.0 and the plugin vise-trailer-cash.",
            no_wallet = "Your account balance cannot be read right now, nothing bought.",
            storage = "Storage", storage_sub = "%d of %d bag spaces used", bag_put = "Stow bag", bag_take = "Take bag %d", bag_take_v = "Take stash bag (%s)", storage_empty = "The storage is empty", bag_goods = "%d goods", no_bag = "You are not carrying a bag.", storage_full = "The storage is full.", hands_full = "You already carry two bags.", bag_stored = "Bag stored.", bag_taken = "Bag taken.", bag_failed = "The game did not move the bag.", storage_far = "Go closer to the trailer.", storage_none = "This trailer has no storage.",
            trader_prompt = "Buy a trailer",
            not_now = "Delivery isn't possible right now.", generic = "Trailer",
        },
        names = names({ "Small Trailer", "Motorbike Trailer", "Boat Trailer", "Smoker Trailer", "Food Trailer",
            "Livestock Trailer", "Box Trailer", "Gooseneck Trailer", "Tipper Trailer", "Fuel Tanker",
            "Car Transporter" }),
    },
    fr = {
        thousands = " ", decimal = ",",
        s = {
            app = "Trailer Hoes", main_sub = "Acheter, livrer, gérer", buy = "Acheter une remorque",
            models = "%d modèles", mine = "Mes remorques", mine_n = "Mes remorques (%d)", close = "Fermer",
            back = "Retour", shop_sub = "Livrée chez vous · %d/%d utilisées",
            owned_sub = "%d sur %d, la plus proche d'abord", deliver = "Me la livrer", sell = "Vendre", route = "Marquer sur le GPS", gps_marked = "%s marquée sur le GPS.", too_near = "%s n'est qu'à %s. Pour une nouvelle livraison, éloignez-vous d'au moins %s.",
            away = "à %s", keep = "Non, la garder", sell_yes = "Oui, vendre : %s", sell_q = "Vendre ?",
            gone = "%s #%d sera supprimée.", arrived = "Livraison arrivée : %s.", coming = "En route : %s.",
            sold = "Vendue : %s.", sell_for = "Oui, vendre pour %s", sold_paid = "Vendue : %s, %s sur le compte.", sold_cash = "Vendue : %s, %s en liquide (le compte l'a refusé).", refunding = "Remboursement en cours …", refund_failed = "Le remboursement a échoué : %s pas vendue.", account_full = "Votre compte est plein (limite %s) : %s pas vendue.", failed = "Échec de la livraison. Détails dans vise.log.",
            menu_failed = "Le menu n'a pas pu s'ouvrir. Détails dans vise.log.",
            none_owned = "Vous n'avez pas encore de remorque.",
            full = "Vous avez déjà %d remorques. Vendez-en une d'abord.",
            no_space = "Pas de place libre ici. Allez sur un espace dégagé ou une route.",
            no_cash = "Pas assez d'argent sur le compte, rien acheté.", paying = "Paiement en cours …",
            pay_failed = "Le paiement a échoué, rien acheté. Il faut VISE 0.5.0 et le plugin vise-trailer-cash.",
            no_wallet = "Le solde de votre compte est illisible pour le moment, rien acheté.",
            storage = "Rangement", storage_sub = "%d sur %d places de sac occupées", bag_put = "Ranger le sac", bag_take = "Prendre le sac %d", bag_take_v = "Prendre le sac (%s)", storage_empty = "Le rangement est vide", bag_goods = "%d marchandises", no_bag = "Tu ne portes pas de sac.", storage_full = "Le rangement est plein.", hands_full = "Tu portes déjà deux sacs.", bag_stored = "Sac rangé.", bag_taken = "Sac pris.", bag_failed = "Le jeu n\x27a pas déplacé le sac.", storage_far = "Approche-toi de la remorque.", storage_none = "Cette remorque n\x27a pas de rangement.",
            trader_prompt = "Acheter une remorque",
            not_now = "Livraison impossible pour le moment.", generic = "Remorque",
        },
        names = names({ "Petite remorque", "Remorque moto", "Remorque porte-bateau", "Remorque barbecue",
            "Remorque snack", "Bétaillère", "Semi-remorque fourgon", "Remorque col-de-cygne", "Semi-remorque benne",
            "Semi-remorque citerne", "Porte-voitures" }),
    },
    es = {
        thousands = ".", decimal = ",",
        s = {
            app = "Trailer Hoes", main_sub = "Comprar, entregar, gestionar", buy = "Comprar remolque",
            models = "%d modelos", mine = "Mis remolques", mine_n = "Mis remolques (%d)", close = "Cerrar",
            back = "Atrás", shop_sub = "Entrega donde estés · %d/%d ocupados",
            owned_sub = "%d de %d, el más cercano primero", deliver = "Traérmelo", sell = "Vender", route = "Marcar en el GPS", gps_marked = "%s marcado en el GPS.", too_near = "%s está a solo %s. Para pedir otra entrega, aléjate al menos %s.",
            away = "a %s", keep = "No, conservarlo", sell_yes = "Sí, vender %s", sell_q = "¿Vender?",
            gone = "Se eliminará %s #%d.", arrived = "Ha llegado: %s.", coming = "En camino: %s.",
            sold = "Vendido: %s.", sell_for = "Sí, vender por %s", sold_paid = "Vendido: %s, %s a tu cuenta.", sold_cash = "Vendido: %s, %s en efectivo (la cuenta no lo aceptó).", refunding = "Abonando el dinero …", refund_failed = "El abono no se completó: %s no vendido.", account_full = "Tu cuenta está llena (límite %s): %s no vendido.", failed = "La entrega falló. Detalles en vise.log.",
            menu_failed = "No se pudo abrir el menú. Detalles en vise.log.",
            none_owned = "Todavía no tienes ningún remolque.", full = "Ya tienes %d remolques. Vende uno primero.",
            no_space = "No hay sitio libre aquí. Ve a una zona despejada o a una carretera.",
            no_cash = "No hay suficiente dinero en la cuenta, no se compró nada.", paying = "Pagando …",
            pay_failed = "El pago no se completó, no se compró nada. Hacen falta VISE 0.5.0 y el plugin vise-trailer-cash.",
            no_wallet = "No se puede leer el saldo de tu cuenta ahora, no se compró nada.",
            storage = "Almacén", storage_sub = "%d de %d huecos para bolsas ocupados", bag_put = "Guardar bolsa", bag_take = "Coger bolsa %d", bag_take_v = "Coger bolsa (%s)", storage_empty = "El almacén está vacío", bag_goods = "%d mercancías", no_bag = "No llevas ninguna bolsa.", storage_full = "El almacén está lleno.", hands_full = "Ya llevas dos bolsas.", bag_stored = "Bolsa guardada.", bag_taken = "Bolsa cogida.", bag_failed = "El juego no movió la bolsa.", storage_far = "Acércate al remolque.", storage_none = "Este remolque no tiene almacén.",
            trader_prompt = "Comprar un remolque",
            not_now = "La entrega no es posible ahora.", generic = "Remolque",
        },
        names = names({ "Remolque pequeño", "Remolque para motos", "Remolque para barcos", "Remolque ahumador",
            "Remolque de comida", "Remolque para ganado", "Semirremolque de caja", "Remolque cuello de cisne",
            "Semirremolque volquete", "Semirremolque cisterna", "Portacoches" }),
    },
    it = {
        thousands = ".", decimal = ",",
        s = {
            app = "Trailer Hoes", main_sub = "Compra, consegna, gestisci", buy = "Compra un rimorchio",
            models = "%d modelli", mine = "I miei rimorchi", mine_n = "I miei rimorchi (%d)", close = "Chiudi",
            back = "Indietro", shop_sub = "Consegna da te · %d/%d occupati",
            owned_sub = "%d di %d, il più vicino prima", deliver = "Consegnalo a me", sell = "Vendi", route = "Segna sul GPS", gps_marked = "%s segnato sul GPS.", too_near = "%s è a soli %s. Per una nuova consegna allontanati di almeno %s.",
            away = "a %s", keep = "No, tienilo", sell_yes = "Sì, vendi %s", sell_q = "Vendere?",
            gone = "%s #%d verrà rimosso.", arrived = "Arrivato: %s.", coming = "In consegna: %s.",
            sold = "Venduto: %s.", sell_for = "Sì, vendi per %s", sold_paid = "Venduto: %s, %s sul conto.", sold_cash = "Venduto: %s, %s in contanti (il conto non li ha accettati).", refunding = "Accredito in corso …", refund_failed = "L'accredito non è andato a buon fine: %s non venduto.", account_full = "Il tuo conto è pieno (limite %s): %s non venduto.", failed = "Consegna non riuscita. Dettagli in vise.log.",
            menu_failed = "Impossibile aprire il menu. Dettagli in vise.log.",
            none_owned = "Non hai ancora un rimorchio.", full = "Hai già %d rimorchi. Vendine prima uno.",
            no_space = "Qui non c'è spazio libero. Spostati in un'area aperta o su una strada.",
            no_cash = "Soldi insufficienti sul conto, niente acquistato.", paying = "Pagamento in corso …",
            pay_failed = "Il pagamento non è andato a buon fine, niente acquistato. Servono VISE 0.5.0 e il plugin vise-trailer-cash.",
            no_wallet = "Il saldo del conto non è leggibile ora, niente acquistato.",
            storage = "Deposito", storage_sub = "%d di %d posti borsa occupati", bag_put = "Deposita borsa", bag_take = "Prendi borsa %d", bag_take_v = "Prendi borsa (%s)", storage_empty = "Il deposito è vuoto", bag_goods = "%d merci", no_bag = "Non porti nessuna borsa.", storage_full = "Il deposito è pieno.", hands_full = "Porti già due borse.", bag_stored = "Borsa depositata.", bag_taken = "Borsa presa.", bag_failed = "Il gioco non ha spostato la borsa.", storage_far = "Avvicinati al rimorchio.", storage_none = "Questo rimorchio non ha deposito.",
            trader_prompt = "Compra un rimorchio",
            not_now = "Consegna non possibile al momento.", generic = "Rimorchio",
        },
        names = names({ "Rimorchio piccolo", "Rimorchio per moto", "Rimorchio per barche", "Rimorchio barbecue",
            "Rimorchio street food", "Rimorchio per bestiame", "Semirimorchio furgonato",
            "Rimorchio a collo d'oca", "Semirimorchio ribaltabile", "Semirimorchio cisterna", "Bisarca" }),
    },
    pt = {
        thousands = ".", decimal = ",",
        s = {
            app = "Trailer Hoes", main_sub = "Comprar, entregar, gerenciar", buy = "Comprar reboque",
            models = "%d modelos", mine = "Meus reboques", mine_n = "Meus reboques (%d)", close = "Fechar",
            back = "Voltar", shop_sub = "Entrega até você · %d/%d em uso",
            owned_sub = "%d de %d, o mais próximo primeiro", deliver = "Entregar para mim", sell = "Vender", route = "Marcar no GPS", gps_marked = "%s marcado no GPS.", too_near = "%s está a só %s. Para pedir outra entrega, afaste-se pelo menos %s.",
            away = "a %s", keep = "Não, manter", sell_yes = "Sim, vender %s", sell_q = "Vender?",
            gone = "%s #%d será removido.", arrived = "Chegou: %s.", coming = "A caminho: %s.",
            sold = "Vendido: %s.", sell_for = "Sim, vender por %s", sold_paid = "Vendido: %s, %s na conta.", sold_cash = "Vendido: %s, %s em dinheiro (a conta não aceitou).", refunding = "Creditando o dinheiro …", refund_failed = "O crédito não foi concluído: %s não vendido.", account_full = "Sua conta está cheia (limite %s): %s não vendido.", failed = "A entrega falhou. Detalhes em vise.log.",
            menu_failed = "Não foi possível abrir o menu. Detalhes em vise.log.",
            none_owned = "Você ainda não tem reboques.", full = "Você já tem %d reboques. Venda um primeiro.",
            no_space = "Não há espaço livre aqui. Vá para uma área aberta ou uma estrada.",
            no_cash = "Saldo insuficiente na conta, nada comprado.", paying = "Pagando …",
            pay_failed = "O pagamento não foi concluído, nada comprado. São precisos o VISE 0.5.0 e o plugin vise-trailer-cash.",
            no_wallet = "Não é possível ler o saldo da conta agora, nada comprado.",
            storage = "Depósito", storage_sub = "%d de %d espaços de bolsa ocupados", bag_put = "Guardar bolsa", bag_take = "Pegar bolsa %d", bag_take_v = "Pegar bolsa (%s)", storage_empty = "O depósito está vazio", bag_goods = "%d mercadorias", no_bag = "Você não está carregando bolsa.", storage_full = "O depósito está cheio.", hands_full = "Você já carrega duas bolsas.", bag_stored = "Bolsa guardada.", bag_taken = "Bolsa pegada.", bag_failed = "O jogo não moveu a bolsa.", storage_far = "Chegue mais perto do reboque.", storage_none = "Este reboque não tem depósito.",
            trader_prompt = "Comprar um reboque",
            not_now = "Entrega indisponível no momento.", generic = "Reboque",
        },
        names = names({ "Reboque pequeno", "Reboque para motos", "Reboque para barcos", "Reboque defumador",
            "Reboque de comida", "Reboque para gado", "Semirreboque baú", "Reboque pescoço de ganso",
            "Semirreboque basculante", "Semirreboque tanque", "Cegonha" }),
    },
    pl = {
        thousands = " ", decimal = ",",
        s = {
            app = "Trailer Hoes", main_sub = "Kupuj, dostarczaj, zarządzaj", buy = "Kup przyczepę",
            models = "Modele: %d", mine = "Moje przyczepy", mine_n = "Moje przyczepy (%d)", close = "Zamknij",
            back = "Wstecz", shop_sub = "Dostawa do ciebie · zajęte %d/%d",
            owned_sub = "%d z %d, najbliższe najpierw", deliver = "Dostarcz do mnie", sell = "Sprzedaj", route = "Zaznacz na GPS", gps_marked = "%s zaznaczono na GPS.", too_near = "%s jest tylko %s stąd. Aby zamówić ponowną dostawę, odejdź co najmniej %s.",
            away = "%s stąd", keep = "Nie, zatrzymaj", sell_yes = "Tak, sprzedaj: %s", sell_q = "Sprzedać?",
            gone = "%s #%d zniknie.", arrived = "Dostarczono: %s.", coming = "W drodze: %s.",
            sold = "Sprzedano: %s.", sell_for = "Tak, sprzedaj za %s", sold_paid = "Sprzedano: %s, %s na konto.", sold_cash = "Sprzedano: %s, %s w gotówce (konto ich nie przyjęło).", refunding = "Zwrot pieniędzy …", refund_failed = "Zwrot nie przeszedł: %s nie sprzedano.", account_full = "Twoje konto jest pełne (limit %s): %s nie sprzedano.", failed = "Dostawa nie powiodła się. Szczegóły w vise.log.",
            menu_failed = "Nie udało się otworzyć menu. Szczegóły w vise.log.",
            none_owned = "Nie masz jeszcze przyczepy.", full = "Masz już %d przyczep. Najpierw sprzedaj jedną.",
            no_space = "Brak wolnego miejsca. Przejdź na otwarty teren lub na drogę.",
            no_cash = "Za mało pieniędzy na koncie, nic nie kupiono.", paying = "Płatność w toku …",
            pay_failed = "Płatność nie przeszła, nic nie kupiono. Wymaga VISE 0.5.0 i wtyczki vise-trailer-cash.",
            no_wallet = "Nie można teraz odczytać salda konta, nic nie kupiono.",
            storage = "Schowek", storage_sub = "Zajęte %d z %d miejsc na torby", bag_put = "Schowaj torbę", bag_take = "Weź torbę %d", bag_take_v = "Weź torbę (%s)", storage_empty = "Schowek jest pusty", bag_goods = "%d towarów", no_bag = "Nie niesiesz torby.", storage_full = "Schowek jest pełny.", hands_full = "Niesiesz już dwie torby.", bag_stored = "Torba schowana.", bag_taken = "Torba wzięta.", bag_failed = "Gra nie przeniosła torby.", storage_far = "Podejdź bliżej przyczepy.", storage_none = "Ta przyczepa nie ma schowka.",
            trader_prompt = "Kup przyczepę",
            not_now = "Dostawa jest teraz niemożliwa.", generic = "Przyczepa",
        },
        names = names({ "Mała przyczepa", "Przyczepa na motocykle", "Przyczepa na łódź", "Przyczepa z wędzarnią",
            "Przyczepa gastronomiczna", "Przyczepa do bydła", "Naczepa kontenerowa", "Przyczepa typu gooseneck",
            "Naczepa wywrotka", "Naczepa cysterna", "Laweta samochodowa" }),
    },
} :: { [string]: Lang }

local lang: Lang = Core.LANGS.en
Core.language = "en"

-- The game's language number (LOCALIZATION::GET_CURRENT_LANGUAGE, numbered as in the previous title:
-- 0 English, 1 French, 2 German, 3 Italian, 4 Spanish, 5 Portuguese, 6 Polish, 7 Russian,
-- 8 Korean, 9 Chinese, 10 Japanese, 11 Mexican Spanish, 12 Chinese simplified) to a code here.
local GAME_LANGS = { [0] = "en", [1] = "fr", [2] = "de", [3] = "it", [4] = "es", [5] = "pt", [6] = "pl", [11] = "es" }
-- The game's own string hash (joaat, lower case), as a 32-bit number.
function Core.joaat(s: string): number
    local h = 0
    for i = 1, #s do
        h = bit32.band(h + string.byte(string.lower(string.sub(s, i, i))), 0xFFFFFFFF)
        h = bit32.band(h + bit32.lshift(h, 10), 0xFFFFFFFF)
        h = bit32.bxor(h, bit32.rshift(h, 6))
    end
    h = bit32.band(h + bit32.lshift(h, 3), 0xFFFFFFFF)
    h = bit32.bxor(h, bit32.rshift(h, 11))
    return bit32.band(h + bit32.lshift(h, 15), 0xFFFFFFFF)
end

-- The title gives the hash of a language code (in game: joaat("en") for English); the previous title gave a number.
local LANG_HASHES: { [number]: string } = {}
for code, ours in { en = "en", ["en-us"] = "en", ["en-gb"] = "en", de = "de", ["de-de"] = "de", fr = "fr",
    ["fr-fr"] = "fr", ["fr-ca"] = "fr", es = "es", ["es-es"] = "es", ["es-mx"] = "es", mx = "es", it = "it",
    ["it-it"] = "it", pt = "pt", ["pt-br"] = "pt", ["pt-pt"] = "pt", br = "pt", pl = "pl", ["pl-pl"] = "pl" } do
    LANG_HASHES[Core.joaat(code)] = ours
end
function Core.language_from_game(n: unknown): string
    if type(n) ~= "number" then
        return "en"
    end
    local u = n % 4294967296
    return LANG_HASHES[u] or GAME_LANGS[n] or "en"
end

-- Picks the language for everything shown; unknown codes give English. Returns the code used.
function Core.set_language(code: string): string
    local l = Core.LANGS[code]
    if l == nil then
        code, l = "en", Core.LANGS.en
    end
    lang = l
    Core.language = code
    return code
end

-- A text in the current language: the key's words with string.format's %s/%d filled in.
function Core.tr(key: string, ...: any): string
    local f = lang.s[key] or Core.LANGS.en.s[key] or key
    if select("#", ...) == 0 then
        return f
    end
    return string.format(f, ...)
end

-- 0.4.0: the game's own name for a model, in the player's language, where the app found one
-- (VISE::_GET_TEXT_LABEL); set by the app
Core.GAME_NAMES = {} :: { [string]: string }

-- A model's name in the current language (nil for a model not in the catalog).
function Core.model_name(model: string): string?
    return Core.GAME_NAMES[model] or lang.names[model] or Core.LANGS.en.names[model]
end

-- ------------------------------------------------------------------ small helpers

local function is_finite(v: unknown): boolean
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end
Core.is_finite = is_finite

-- "0x" and 16 hex digits, upper case; nil for anything else.
function Core.normalize_hash(v: unknown): string?
    if type(v) ~= "string" then
        return nil
    end
    local digits = string.match(v, "^0[xX](%x+)$")
    if digits == nil or #digits > 16 then
        return nil
    end
    local h = "0x" .. string.rep("0", 16 - #digits) .. string.upper(digits)
    if h == "0x0000000000000000" then
        return nil
    end
    return h
end

function Core.catalog_entry(hash: string): CatalogEntry?
    local h = Core.normalize_hash(hash)
    for _, e in Core.CATALOG do
        if e.hash == h then
            return e
        end
    end
    return nil
end

-- A trailer's name in the current language: its model's name, else the name it was saved with.
function Core.trailer_name(t: Trailer): string
    local e = Core.catalog_entry(t.hash)
    return (if e then Core.model_name(e.model) else nil) or t.name
end

-- 12000 -> "$12.000" (thousands separator of the current language)
function Core.format_price(n: number): string
    local s = tostring(math.max(0, math.floor(n)))
    local out = ""
    while #s > 3 do
        out = lang.thousands .. string.sub(s, -3) .. out
        s = string.sub(s, 1, -4)
    end
    return "$" .. s .. out
end

-- 87 -> "87 m", 1530 -> "1,5 km"
function Core.format_distance(m: number): string
    if not is_finite(m) or m < 0 then
        return "?"
    end
    if m < 1000 then
        return tostring(math.floor(m + 0.5)) .. " m"
    end
    local tenths = math.floor(m / 100 + 0.5)
    return tostring(tenths // 10) .. lang.decimal .. tostring(tenths % 10) .. " km"
end

-- Cuts UTF-8 text to at most max_bytes without splitting a character.
function Core.utf8_cut(s: string, max_bytes: number): string
    if #s <= max_bytes then
        return s
    end
    local cut = max_bytes
    -- step back over continuation bytes (10xxxxxx) so the cut lands on a character start
    while cut > 0 do
        local b = string.byte(s, cut + 1)
        if b == nil or bit32.band(b, 0xC0) ~= 0x80 then
            break
        end
        cut -= 1
    end
    return string.sub(s, 1, cut)
end

-- Text the game's labels and prompts accept: no control characters, 1..max bytes.
function Core.clean_text(v: unknown, max_bytes: number): string?
    if type(v) ~= "string" then
        return nil
    end
    local s = string.gsub(v, "%c", " ")
    s = string.match(s, "^%s*(.-)%s*$") or ""
    if s == "" then
        return nil
    end
    return Core.utf8_cut(s, max_bytes)
end

function Core.dist2d(ax: number, ay: number, bx: number, by: number): number
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

-- ------------------------------------------------------------------ the save

-- One saved trailer, checked; nil when it can't be used.
function Core.check_trailer(v: unknown): Trailer?
    if type(v) ~= "table" then
        return nil
    end
    local t = v :: { [string]: unknown }
    local id = t.id
    if not is_finite(id) or (id :: number) < 1 or (id :: number) ~= math.floor(id :: number) then
        return nil
    end
    local hash = Core.normalize_hash(t.hash)
    if hash == nil then
        return nil
    end
    if not (is_finite(t.x) and is_finite(t.y) and is_finite(t.z)) then
        return nil
    end
    local heading = if is_finite(t.heading) then t.heading :: number else 0
    local entry = Core.catalog_entry(hash)
    local name = Core.clean_text(t.name, Core.MAX_NAME_BYTES)
        or (if entry then entry.name else "Anhänger")
    return {
        id = id :: number,
        hash = hash,
        name = name,
        x = t.x :: number,
        y = t.y :: number,
        z = t.z :: number,
        heading = heading,
    }
end

export type SaveData = { trailers: { Trailer }, next_id: number, dropped: number }

-- Reads what vise.storage gave back for the "save" key. Bad entries and duplicate ids are
-- dropped (counted in `dropped`); never more than MAX_OWNED trailers.
function Core.load_save(raw: unknown): SaveData
    local out: SaveData = { trailers = {}, next_id = 1, dropped = 0 }
    if type(raw) ~= "table" then
        return out
    end
    local r = raw :: { [string]: unknown }
    local list = r.trailers
    local seen: { [number]: boolean } = {}
    local max_id = 0
    if type(list) == "table" then
        for _, item in list :: { unknown } do
            local t = Core.check_trailer(item)
            if t == nil or seen[t.id] or #out.trailers >= Core.MAX_OWNED then
                out.dropped += 1
            else
                seen[t.id] = true
                table.insert(out.trailers, t)
                max_id = math.max(max_id, t.id)
            end
        end
    end
    local next_id = r.next_id
    if is_finite(next_id) and (next_id :: number) > max_id then
        out.next_id = math.floor(next_id :: number)
    else
        out.next_id = max_id + 1
    end
    return out
end

local function round(v: number, step: number): number
    return math.floor(v / step + 0.5) * step
end

-- What goes into vise.storage: plain JSON values only, positions rounded to centimetres.
function Core.make_save(trailers: { Trailer }, next_id: number): { [string]: any }
    local list = {}
    for _, t in trailers do
        table.insert(list, {
            id = t.id,
            hash = t.hash,
            name = t.name,
            x = round(t.x, 0.01),
            y = round(t.y, 0.01),
            z = round(t.z, 0.01),
            heading = round(t.heading, 0.001),
        })
    end
    return { version = Core.SAVE_VERSION, next_id = next_id, trailers = list }
end

-- 0.4.0: the trailers as one line for the player's story save (vise.gameui.save_set, at most 4096 bytes):
-- "T1;<next id>;<id>,<model hash>,<x>,<y>,<z>,<heading>;..." Names come back from the catalog.
function Core.encode_save(trailers: { Trailer }, next_id: number): string
    local parts = { "T1", tostring(math.floor(next_id)) }
    for _, t in trailers do
        table.insert(parts, string.format("%d,%s,%.2f,%.2f,%.2f,%.3f", t.id, t.hash, t.x, t.y, t.z, t.heading))
    end
    return table.concat(parts, ";")
end

-- The other way: what Core.load_save takes (nil for anything else).
function Core.decode_save(s: unknown): { [string]: any }?
    if type(s) ~= "string" then
        return nil
    end
    local parts = string.split(s, ";")
    if parts[1] ~= "T1" then
        return nil
    end
    local list = {}
    for i = 3, #parts do
        local f = string.split(parts[i], ",")
        local e = Core.catalog_entry(f[2] or "")
        table.insert(list, { id = tonumber(f[1]), hash = f[2], name = if e then e.name else "Trailer",
            x = tonumber(f[3]), y = tonumber(f[4]), z = tonumber(f[5]), heading = tonumber(f[6]) })
    end
    return { version = Core.SAVE_VERSION, next_id = tonumber(parts[2]), trailers = list }
end

function Core.find_trailer(trailers: { Trailer }, id: number): (Trailer?, number?)
    for i, t in trailers do
        if t.id == id then
            return t, i
        end
    end
    return nil, nil
end

-- Adds a trailer of catalog entry `entry` at a spot; returns it and the next free id, or nil
-- and a reason when the list is full.
function Core.add_trailer(trailers: { Trailer }, next_id: number, entry: CatalogEntry,
    x: number, y: number, z: number, heading: number): (Trailer?, number | string)
    if #trailers >= Core.MAX_OWNED then
        return nil, "full"
    end
    local t: Trailer = {
        id = next_id,
        hash = entry.hash,
        name = entry.name,
        x = x,
        y = y,
        z = z,
        heading = heading,
    }
    table.insert(trailers, t)
    return t, next_id + 1
end

function Core.remove_trailer(trailers: { Trailer }, id: number): boolean
    local _, i = Core.find_trailer(trailers, id)
    if i == nil then
        return false
    end
    table.remove(trailers, i)
    return true
end

-- Stores a new position when the trailer moved more than `min_move` metres or turned.
-- Returns true when something changed (the save is then due).
function Core.update_position(t: Trailer, x: number, y: number, z: number, heading: number,
    min_move: number): boolean
    if not (is_finite(x) and is_finite(y) and is_finite(z)) then
        return false
    end
    if x == 0 and y == 0 and z == 0 then
        return false -- what the game answers for an entity it no longer has
    end
    local dx, dy, dz = x - t.x, y - t.y, z - t.z
    local moved = dx * dx + dy * dy + dz * dz > min_move * min_move
    local turned = is_finite(heading) and math.abs(heading - t.heading) > 0.05
    if not moved and not turned then
        return false
    end
    t.x, t.y, t.z = x, y, z
    if is_finite(heading) then
        t.heading = heading
    end
    return true
end

-- ------------------------------------------------------------------ deliveries

-- Heading (radians) of a forward vector, the way the game measures it.
function Core.heading_from_forward(fx: number, fy: number): number
    return math.atan2(-fx, fy)
end

-- Where a delivered trailer goes, from the player's position and forward vector.
-- On foot: beside the player, to the right and a bit ahead, facing the same way.
-- In a vehicle: behind it, facing the same way, ready to hitch.
function Core.delivery_spot(px: number, py: number, pz: number, fx: number, fy: number,
    in_vehicle: boolean, settings: { side: number, ahead: number, behind: number, lift: number })
    : (number, number, number, number)
    local len = math.sqrt(fx * fx + fy * fy)
    if not is_finite(len) or len < 0.001 then
        fx, fy, len = 0, 1, 1
    end
    fx, fy = fx / len, fy / len
    local rx, ry = fy, -fx -- right of forward
    local x, y
    if in_vehicle then
        x = px - fx * settings.behind
        y = py - fy * settings.behind
    else
        x = px + rx * settings.side + fx * settings.ahead
        y = py + ry * settings.side + fy * settings.ahead
    end
    return x, y, pz + settings.lift, Core.heading_from_forward(fx, fy)
end

-- Places to try for a delivery, best first: { x, y, heading }. The script checks each in the
-- world (ground, room, nothing above, a clear line to you) and takes the first that passes.
-- In a vehicle: behind it in line for coupling, then a little to either side, then farther.
-- On foot: beside you, then in rings around you; all facing the way you face.
export type Spot = { x: number, y: number, heading: number, road: boolean?, kind: string? }
function Core.delivery_candidates(px: number, py: number, fx: number, fy: number, in_vehicle: boolean,
    settings: { side: number, ahead: number, behind: number, lift: number }): { Spot }
    local len = math.sqrt(fx * fx + fy * fy)
    if not is_finite(len) or len < 0.001 then
        fx, fy, len = 0, 1, 1
    end
    fx, fy = fx / len, fy / len
    local rx, ry = fy, -fx
    local h = Core.heading_from_forward(fx, fy)
    local out: { Spot } = {}
    local function add(back: number, right: number)
        table.insert(out, { x = px - fx * back + rx * right, y = py - fy * back + ry * right, heading = h })
    end
    if in_vehicle then
        for _, back in { settings.behind, settings.behind + 4, settings.behind + 9, settings.behind - 3 } do
            add(back, 0)
            add(back, 3.5)
            add(back, -3.5)
        end
        for _, right in { 7, -7 } do
            add(0, right)
        end
    else
        add(-settings.ahead, settings.side)
        add(-settings.ahead, -settings.side)
        for _, r in { 8.0, 12.0, 17.0, 23.0 } do
            for i = 0, 7 do
                local a = i * math.pi / 4
                local ox, oy = math.cos(a) * r, math.sin(a) * r
                table.insert(out, { x = px + ox, y = py + oy, heading = h })
            end
        end
    end
    return out
end

-- Places farther off (since 0.3.24), best first. `roads` are road spots the script found:
-- kind "kerb" (the game's side-of-road position) or "road" (in a lane). Order (0.3.25): the side of
-- a road and open ground in rings around you (a car park, a yard) mixed, then lanes; a random order
-- that leans towards the middle of the range, so it is not always the same place.
-- Only spots between range[1] and range[2] metres from you. rnd(): 0..1 (math.random).
function Core.far_candidates(px: number, py: number, fx: number, fy: number, roads: { Spot },
    range: { number }, rnd: () -> number): { Spot }
    local len = math.sqrt(fx * fx + fy * fy)
    if not is_finite(len) or len < 0.001 then
        fx, fy, len = 0, 1, 1
    end
    fx, fy = fx / len, fy / len
    local lo, hi = range[1], range[2]
    local mid = (lo + hi) / 2
    local groups: { [string]: { { s: Spot, key: number } } } = { side = {}, road = {} }
    local function add(s: Spot)
        local d = math.sqrt((s.x - px) ^ 2 + (s.y - py) ^ 2)
        local g = if s.kind == "kerb" or s.kind == "open" then groups.side else groups.road
        if g and d >= lo and d <= hi then
            -- nearer the middle of the range is better; the random part mixes them up
            table.insert(g, { s = s, key = math.abs(d - mid) / (hi - lo) + rnd() * 0.8 })
        end
    end
    for _, r in roads do
        add(r)
    end
    local h = Core.heading_from_forward(fx, fy)
    local turn = rnd() * math.pi * 2
    for ring, r in { lo + 2, (lo + hi) / 2, hi - 4 } do
        for i = 0, 7 do
            local a = turn + (i + ring * 0.5) * math.pi / 4
            add({ x = px + math.cos(a) * r, y = py + math.sin(a) * r, heading = h, kind = "open" })
        end
    end
    local out: { Spot } = {}
    for _, kind in { "side", "road" } do
        local g = groups[kind]
        table.sort(g, function(a, b)
            return a.key < b.key
        end)
        for _, e in g do
            table.insert(out, e.s)
        end
    end
    return out
end

-- Free places in car parks (0.3.33): beside parked cars, as the stalls next to them (side by
-- side, same heading) and the places before and behind them (cars parked along a kerb). cars:
-- parked cars, { x, y, heading, near_road? }. Only places lo..hi metres from (px, py), not on a car, one per
-- place; the nearest to the middle of the range first. The caller checks each for room.
-- 0.3.44: a car in a driveway is no car park (a trailer ended up in a front yard). Stalls beside a car
-- only in a row of 3 or more cars side by side; places before and behind it only in a line of 2 or
-- more parked one behind the other, and not when the caller found no road beside it (near_road false).
local function rows(cars: { { x: number, y: number, heading: number, near_road: boolean? } }, side: boolean): { number }
    local function linked(a: any, b: any): boolean
        local dh = math.abs((a.heading - b.heading + math.pi) % (2 * math.pi) - math.pi)
        if dh > 0.35 and math.abs(dh - math.pi) > 0.35 then
            return false
        end
        local fx, fy = -math.sin(a.heading), math.cos(a.heading)
        local dx, dy = b.x - a.x, b.y - a.y
        local along, across = math.abs(dx * fx + dy * fy), math.abs(dx * fy - dy * fx)
        if side then
            return across >= 1.8 and across <= 4.5 and along <= 2.0
        end
        return along >= 3.5 and along <= 9.0 and across <= 1.5
    end
    local size: { number } = {}
    local seen: { [number]: boolean } = {}
    for i = 1, #cars do
        if not seen[i] then
            local group, todo = {}, { i }
            seen[i] = true
            while #todo > 0 do
                local k = table.remove(todo) :: number
                table.insert(group, k)
                for j = 1, #cars do
                    if not seen[j] and linked(cars[k], cars[j]) then
                        seen[j] = true
                        table.insert(todo, j)
                    end
                end
            end
            for _, k in group do
                size[k] = #group
            end
        end
    end
    return size
end

function Core.parking_candidates(cars: { { x: number, y: number, heading: number, near_road: boolean? } }, px: number,
    py: number, lo: number, hi: number): { Spot }
    local mid = (lo + hi) / 2
    local side_rows, line_rows = rows(cars, true), rows(cars, false)
    local found: { { s: Spot, key: number } } = {}
    local function free(x: number, y: number): boolean
        for _, c in cars do
            if (c.x - x) ^ 2 + (c.y - y) ^ 2 < 2.4 * 2.4 then
                return false
            end
        end
        for _, f in found do
            if (f.s.x - x) ^ 2 + (f.s.y - y) ^ 2 < 1.5 * 1.5 then
                return false
            end
        end
        return true
    end
    for ci, c in cars do
        local fx, fy = -math.sin(c.heading), math.cos(c.heading)
        local rx, ry = fy, -fx
        local offsets: { { number } } = {}
        if side_rows[ci] >= 3 then
            for _, o in { { 0, 3.0 }, { 0, -3.0 }, { 0, 6.0 }, { 0, -6.0 } } do
                table.insert(offsets, o)
            end
        end
        if line_rows[ci] >= 2 and c.near_road ~= false then
            table.insert(offsets, { 6.5, 0 })
            table.insert(offsets, { -6.5, 0 })
        end
        for _, o in offsets do
            local x = c.x + fx * o[1] + rx * o[2]
            local y = c.y + fy * o[1] + ry * o[2]
            local d = math.sqrt((x - px) ^ 2 + (y - py) ^ 2)
            if d >= lo and d <= hi and free(x, y) then
                table.insert(found, { s = { x = x, y = y, heading = c.heading, kind = "park" }, key = math.abs(d - mid) })
            end
        end
    end
    table.sort(found, function(a, b)
        return a.key < b.key
    end)
    local out: { Spot } = {}
    for _, f in found do
        table.insert(out, f.s)
    end
    return out
end


-- Corners of a trailer's ground rectangle at a spot (half length, half width), clockwise:
-- front right, back right, back left, front left. Heading in radians (0 = north, + = left).
function Core.footprint(x: number, y: number, heading: number, half_len: number, half_wid: number): { number }
    local fx, fy = -math.sin(heading), math.cos(heading)
    local rx, ry = fy, -fx
    local q = {}
    for _, c in { { 1, 1 }, { -1, 1 }, { -1, -1 }, { 1, -1 } } do
        table.insert(q, x + fx * half_len * c[1] + rx * half_wid * c[2])
        table.insert(q, y + fy * half_len * c[1] + ry * half_wid * c[2])
    end
    return q
end

-- Marker visibility like the game's markers over your own vehicles: hidden right next to it,
-- full in the middle, fading out towards the far end. 0..1.
function Core.marker_alpha(d: number, near: number, full_from: number, fade_from: number, far: number): number
    if not is_finite(d) or d < near or d >= far then
        return 0
    end
    if d < full_from then
        return (d - near) / math.max(0.001, full_from - near)
    end
    if d > fade_from then
        return (far - d) / math.max(0.001, far - fade_from)
    end
    return 1
end

-- ------------------------------------------------------------------ world streaming

-- Which owned trailers should be put into the world and which taken out, given the player's
-- position and the ids that are in the world now (live[id] = true).
-- spawn: the nearest not-live trailer within load_radius (one at a time), or nil.
-- unload: every live trailer farther than unload_radius.
function Core.plan_world(trailers: { Trailer }, live: { [number]: boolean }, px: number, py: number,
    load_radius: number, unload_radius: number): (Trailer?, { Trailer })
    local spawn: Trailer? = nil
    local best = math.huge
    local unload = {}
    for _, t in trailers do
        local d = Core.dist2d(px, py, t.x, t.y)
        if live[t.id] then
            if d > unload_radius then
                table.insert(unload, t)
            end
        elseif d <= load_radius and d < best then
            best = d
            spawn = t
        end
    end
    return spawn, unload
end

export type Candidate = { handle: string, hash: string, x: number, y: number, z: number }

-- After VISE::_CREATE_VEHICLE: the new vehicle is the one of the model, near the spot, that
-- was not there before and is not one of ours (`taken[handle]`). "There before" is a handle in
-- `before`, or a vehicle of the model standing at the same place as one in `before_list`
-- (handles of one vehicle need not read the same in two calls). Returns the nearest within
-- max_dist, or nil.
function Core.pick_new_vehicle(cands: { Candidate }, hash: string, before: { [string]: boolean },
    taken: { [string]: boolean }, x: number, y: number, z: number, max_dist: number,
    before_list: { Candidate }?): string?
    local want = Core.normalize_hash(hash)
    local best: string? = nil
    local best_d = max_dist * max_dist
    for _, c in cands do
        if Core.normalize_hash(c.hash) == want and not before[c.handle] and not taken[c.handle] then
            local old = false
            for _, b in before_list or {} do
                if Core.normalize_hash(b.hash) == want and math.abs(b.x - c.x) < 0.5 and math.abs(b.y - c.y) < 0.5
                    and math.abs(b.z - c.z) < 0.5 then
                    old = true
                    break
                end
            end
            local dx, dy, dz = c.x - x, c.y - y, c.z - z
            local d = dx * dx + dy * dy + dz * dz
            if not old and d <= best_d then
                best_d = d
                best = c.handle
            end
        end
    end
    return best
end

-- The vehicle of the model nearest to a point within `radius`, not one of `taken`: a trailer
-- of ours the game still has at its saved spot (after a save load or a reload).
function Core.nearest_of_model(cands: { Candidate }, hash: string, taken: { [string]: boolean }, x: number,
    y: number, z: number, radius: number): Candidate?
    local want = Core.normalize_hash(hash)
    local best: Candidate? = nil
    local best_d = radius * radius
    for _, c in cands do
        if Core.normalize_hash(c.hash) == want and not taken[c.handle] then
            local dx, dy, dz = c.x - x, c.y - y, c.z - z
            local d = dx * dx + dy * dy + dz * dz
            if d <= best_d then
                best_d = d
                best = c
            end
        end
    end
    return best
end

-- Merges candidate lists from several lookups; one entry per handle.
-- One list from several lookups. The same vehicle can come back under two handle strings from
-- two lookups, so one of the same model within 0.3 m of one already taken counts as the same.
function Core.merge_candidates(lists: { { Candidate } }): { Candidate }
    local out: { Candidate } = {}
    local seen: { [string]: boolean } = {}
    for _, list in lists do
        for _, c in list do
            local dup = seen[c.handle] == true
            if not dup then
                for _, o in out do
                    if o.hash == c.hash and (o.x - c.x) ^ 2 + (o.y - c.y) ^ 2 + (o.z - c.z) ^ 2 < 0.09 then
                        dup = true
                        break
                    end
                end
            end
            if not dup then
                seen[c.handle] = true
                table.insert(out, c)
            end
        end
    end
    return out
end

-- Natives the script calls by hash: some names are not in the game's name table at run time
-- (VISE's UI kit says so), the hashes always work. Hashes from VISE's 1.0.2.1 native map.
Core.NATIVE_HASH = {
    ["VEHICLE::GET_CLOSEST_VEHICLE"] = "0xC9BAE7E4AD0BA2FC",
    ["VEHICLE::DELETE_VEHICLE"] = "0x73B58F071DF56F62",
    ["ENTITY::DELETE_ENTITY"] = "0x42E65B68B32C7387",
    ["ENTITY::IS_ENTITY_A_VEHICLE"] = "0xA03313B33C26950B",
    ["MAP::BLIP_ADD_FOR_ENTITY"] = "0x2591839EDC08B3D0",
    ["MAP::SET_BLIP_SPRITE"] = "0xF812ADA38B08B2CD",
    ["MAP::REMOVE_BLIP"] = "0xB8555AB50D3C3625",
    ["HUD::SET_BLIP_SCALE"] = "0x84D05DA82C78BBE9",
    ["HUD::SET_TEXT_RENDER_ID"] = "0xD72A98A81AAF321E",
    ["HUD::GET_DEFAULT_SCRIPT_RENDERTARGET_RENDER_ID"] = "0x92C93F43E72CA7D7",
    ["GRAPHICS::_ALLOCATE_RENDER_TARGET"] = "0x1C97BB4B57671734",
    ["GRAPHICS::_DEALLOCATE_RENDER_TARGET"] = "0xB349B42239365CDF",
    ["GRAPHICS::_UPDATE_RENDER_TARGET_ON_ENTITY"] = "0x8322B5196D98C143",
    ["HUD::_GET_ENTITY_RENDER_TARGET_ID"] = "0x05DB53CE80F94EE6",
    ["GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD"] = "0x3374F13934AF2850",
    ["GRAPHICS::GET_ACTUAL_SCREEN_RESOLUTION"] = "0xB7AE79EB148BBA50",
    ["MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD"] = "0x9CE61954D5D63565",
    ["SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE"] = "0x5CE1AA79C886F927",
    ["SHAPETEST::GET_SHAPE_TEST_RESULT"] = "0xAEF704E212175383",
    ["PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING"] = "0x34DBCCABDC3002B3",
    ["PATH::GET_POSITION_BY_SIDE_OF_ROAD"] = "0x737FF61BE90B904E", -- (v3, int, &out v3) -> bool
    -- the wallet (read only; up to 0.3.65)
    ["INVENTORY::_INVENTORY_GET_INVENTORY_ID_FROM_PED"] = "0x5C09919CEC2DCB5D",
    ["INVENTORY::_INVENTORY_GET_ITEM_QUANTITY_IN_PATHSET"] = "0xF130826A5222E183",
    -- 0.3.41 test: do trailers have an inventory, as car trunks do
    ["INVENTORY::_INVENTORY_CAN_VEHICLE_HAVE_INVENTORY"] = "0x3BA6786D32DAC86E",
    ["INVENTORY::_INVENTORY_GET_INVENTORY_ID_FROM_VEHICLE"] = "0xE4281958371DFEEC",
    -- 0.3.42 test: the trunk storage action on a trailer
    ["PLAYER::_REGISTER_ENTITY_INTERACTION"] = "0x43248C3614268FBD",
    ["PLAYER::_UNREGISTER_STANDALONE_INTERACTION"] = "0x00F6E2618E1D85F7",
    ["PLAYER::_GET_STORED_INTERACTION_ENTITY"] = "0xD17899AA468EB30F",
    ["PLAYER::_GET_LOCAL_PLAYER_INTERACTION_ACTIVE"] = "0xDFE5F354C7FB0E05",
    -- 0.3.45 test: listing inventories (reads only)
    ["INVENTORY::_INVENTORY_FIND_GUID_AT_SLOT"] = "0x1CBF7518D855D957",
    ["INVENTORY::INVENTORY_GET_CHILDREN_IN_SLOT_COUNT"] = "0x60C53ABAFCC11B47",
    ["INVENTORY::_INVENTORY_GET_CHILDREN_IN_SLOT_ITEM"] = "0x4DA0A53541FEDA8E",
    ["INVENTORY::_INVENTORY_GET_ITEM_QUANTITY_WITH_GUID"] = "0xFDC7DDEE3681F2DC",
    ["INVENTORY::_INVENTORY_GET_CHARACTER_ROOT_GUID"] = "0x3A4F8A203A40DC55",
    -- 0.3.49: the trailer storage moves bags
    ["INVENTORY::_INVENTORY_TRANSFER_ITEM"] = "0x7145869C1D7EF209",
    -- 0.3.52: the game's trunk animation hands out and takes in the bag
    ["ENTITY::_SET_EXTRA_ITEM_FOR_ENTITY"] = "0x11F70E936A5BD8C4",
    ["TASK::_TASK_VEHICLE_STORAGE_INTERACTION"] = "0x485347F7F7732E64",
    ["ENTITY::_DELETE_CARRIABLE"] = "0x50E65678F2F24D49",
    ["INVENTORY::INVENTORY_GET_INVENTORY_ITEM"] = "0x3B546F7668FF1710",
    ["ENTITY::_GET_INFO_FOR_ITEM_ON_ENTITY"] = "0x55B7A478431ADA8F",
    ["ENTITY::SET_ENTITY_NO_COLLISION_ENTITY"] = "0x7DDC3C721FC840F9",
    ["VEHICLE::_GET_VEHICLE_DOORWAY_POSITION"] = "0x81289C2011ED8A5D",
    ["ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME"] = "0x3893EDB145357016",
    -- 0.3.50: the trunk at the trailer's back, the bag on your back
    ["PLAYER::_REGISTER_INTERACTION_GROUP"] = "0x4C941FA2C85614FE",
    ["PLAYER::_ADD_INTERACTION_OPTION"] = "0xA484B343073ABC02",
    ["PLAYER::_SET_PLAYER_ACTION_PROMPT_LABEL"] = "0x6377BDA09140EF83",
    ["PLAYER::_GRANT_INTERACTION_GROUP"] = "0x2BE0C75F0255927C",
    ["PLAYER::_UNREGISTER_INTERACTION_GROUP"] = "0xD00BBC05BA38C563",
    ["PLAYER::_IS_INTERACTION_GROUP_VALID"] = "0x930F936E10AE013E",
    ["ENTITY::_GET_ENTITY_ATTACHED_AT_SLOT"] = "0x198C46E39DEC3567",
    ["ENTITY::SET_ENTITY_AS_MISSION_ENTITY"] = "0xF7D1A79123E63D77",
    ["ENTITY::DETACH_ENTITY"] = "0x4071352C9B321629",
    ["INVENTORY::_SET_ITEM_FOR_ENTITY"] = "0x9B10D2F10DC7C11E",
    ["TASK::TASK_CARRIABLE"] = "0x0CA3380A0F4B08A6",
    ["VEHICLE::SET_VEHICLE_DOOR_OPEN"] = "0x5B98DBEDAAF31C6D",
    ["VEHICLE::SET_VEHICLE_DOOR_SHUT"] = "0xE02F15F695C3DB46",
    ["ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS"] = "0x4F1ED7B7E7660CD7",
    ["MISC::GET_MODEL_DIMENSIONS"] = "0x2FAB58182347222A",
    ["MAP::BLIP_ADD_FOR_COORDS"] = "0x09692FFDAAB262AC",
    ["MAP::SET_BLIP_COORDS"] = "0x1DC2B631B0098B0A",
    ["ENTITY::SET_ENTITY_COORDS"] = "0xF9F5FD94F97BC258",
    ["ENTITY::SET_ENTITY_VISIBLE"] = "0x37B27ED0E86B4B03",
    ["ENTITY::FREEZE_ENTITY_POSITION"] = "0x294E68AB82610485",
    ["VEHICLE::SET_VEHICLE_HAS_BEEN_OWNED_BY_PLAYER"] = "0x12C6863A44A5C057",
    ["VEHICLE::SET_VEHICLE_IS_STOLEN"] = "0x200DA36593CD037E",
    ["VEHICLE::SET_VEHICLE_INFLUENCES_WANTED_LEVEL"] = "0x02AFE25D3E7BD0BF",
    ["VEHICLE::SET_VEHICLE_IS_WANTED"] = "0x61DEA2C9752A9062",
    ["VEHICLE::IS_VEHICLE_STOLEN"] = "0x14E9193CDDCCA2CF",
    ["LOCALIZATION::GET_CURRENT_LANGUAGE"] = "0x397CA033246E825A",
    ["MAP::BLIP_ADD_MODIFIER"] = "0x40E921D099D2C9B5",
    ["MAP::BLIP_REMOVE_MODIFIER"] = "0xC2873E904FA62842",
    ["MAP::_BLIP_SET_ATTACHED_ENTITY"] = "0x62918CED7CBC0752",
    ["MAP::DOES_BLIP_EXIST"] = "0xBF7F4C4E327D05E8",
    ["ENTITY::SET_ENTITY_COLLISION"] = "0xF6BAC47309907DF6",
    ["ENTITY::_DELETE_ENTITY_DEFERRED"] = "0x18DF83E9A16B15F6",
    -- the delivery by pickup (hashes from the game's merged native list)
    ["VEHICLE::ATTACH_VEHICLE_TO_TRAILER"] = "0x7423906E9A963923",
    ["VEHICLE::DETACH_VEHICLE_FROM_TRAILER"] = "0xC2AA01AE86445C34",
    ["VEHICLE::IS_VEHICLE_ATTACHED_TO_TRAILER"] = "0xC427798F0A4DD78D",
    ["PED::SET_PED_INTO_VEHICLE"] = "0x61E3F9C208A4F29D",
    ["PED::IS_PED_MALE"] = "0x8B7745B99260A055",
    ["PED::IS_PED_IN_VEHICLE"] = "0xD86446245C11B5F8",
    ["PED::DELETE_PED"] = "0x066C9A3A33F10EBF",
    ["PED::SET_PED_KEEP_TASK"] = "0xF043FD1068E2C789",
    ["PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS"] = "0x9268240B607556B2",
    ["ENTITY::SET_PED_AS_NO_LONGER_NEEDED"] = "0xC9AB631CDA6A22BD",
    ["ENTITY::SET_VEHICLE_AS_NO_LONGER_NEEDED"] = "0xBE729DC69D64058B",
    ["ENTITY::GET_ENTITY_SPEED"] = "0x5ACC207E04945AEF",
    ["ENTITY::SET_ENTITY_HEADING"] = "0xBA3B9AE430D463F9",
    ["ENTITY::IS_ENTITY_DEAD"] = "0x18AFB44582A4E077",
    ["MISC::_GET_PED_FROM_INDEXED_ITEM"] = "0xBF98232BC004EAAC",
    ["TASK::TASK_VEHICLE_DRIVE_TO_COORD"] = "0x9A6288581D5D55D0",
    ["TASK::TASK_VEHICLE_DRIVE_WANDER"] = "0x62CC82FFB7FEBD6A",
    ["ENTITY::GET_ENTITY_ALPHA"] = "0xB050D415E44AFE9D",
    ["ENTITY::RESET_ENTITY_ALPHA"] = "0xB88626548BB4610B",
    ["ENTITY::IS_ENTITY_VISIBLE"] = "0x805BFB3500369134",
    ["TASK::TASK_ENTER_VEHICLE"] = "0xB92F63573DF1AF55",
    ["VEHICLE::_GET_VEHICLE_MOD_ITEM_SLOT"] = "0xAC7E989CA0303B7A",
    ["VEHICLE::_PRELOAD_MOD_ITEM_ASSET"] = "0x813BB26FB97959B2",
    ["VEHICLE::_IS_MOD_INSTALLED_ON_VEHICLE"] = "0x2A3EF9B7C56C783A",
    ["VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE"] = "0xF8D9720AB9633C40",
    ["PHYSICS::ACTIVATE_PHYSICS"] = "0x0F1DF8CF8EFCEE52",
    ["VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY"] = "0xFE1F80AD8D9CCCDA",
    ["VEHICLE::GET_VEHICLE_TRAILER_VEHICLE"] = "0x613CF8BE307985DC",
    ["VEHICLE::_IS_TRAILER_ATTACHED"] = "0x1595C752D7F33290",
}

-- Where the pickup must stop so the trailer it pulls ends on the spot: ahead of the spot along
-- its heading by both half lengths and a gap. heading in radians, forward is (-sin, cos).
function Core.pull_point(x: number, y: number, heading: number, half_truck: number, half_trailer: number): (number, number)
    local d = half_truck + half_trailer + 0.6
    return x - math.sin(heading) * d, y + math.cos(heading) * d
end

-- The heading of a road node that faces from it towards a point (the node's own, or turned
-- round when the point is behind it).
function Core.facing(node_h: number, nx: number, ny: number, tx: number, ty: number): number
    local fx, fy = -math.sin(node_h), math.cos(node_h)
    if fx * (tx - nx) + fy * (ty - ny) >= 0 then
        return node_h
    end
    local h = node_h + math.pi
    if h > math.pi then
        h -= 2 * math.pi
    end
    return h
end

-- Where a point of the phone's display is, given its four corners on the screen (clockwise
-- from top left: x1,y1 .. x4,y4) and u, v in 0..1 across and down the display.
function Core.quad_point(q: { number }, u: number, v: number): (number, number)
    local tx = q[1] + (q[3] - q[1]) * u
    local ty = q[2] + (q[4] - q[2]) * u
    local bx = q[7] + (q[5] - q[7]) * u
    local by = q[8] + (q[6] - q[8]) * u
    return tx + (bx - tx) * v, ty + (by - ty) * v
end

-- The upright box around the four corners: x, y, w, h.
function Core.quad_box(q: { number }): (number, number, number, number)
    local x1 = math.min(q[1], q[3], q[5], q[7])
    local x2 = math.max(q[1], q[3], q[5], q[7])
    local y1 = math.min(q[2], q[4], q[6], q[8])
    local y2 = math.max(q[2], q[4], q[6], q[8])
    return x1, y1, x2 - x1, y2 - y1
end

-- ------------------------------------------------------------------ menus

-- A row of the app. text: on the left; detail: on the right (price, distance, count);
-- list: the text for the game's list menu, which has no right column (nil = text).
export type Row = { text: string, detail: string?, list: string?, action: string, arg: number? }

local function row(text: string, action: string, arg: number?, detail: string?, list: string?): Row
    return {
        text = Core.utf8_cut(text, 200),
        detail = if detail then Core.utf8_cut(detail, 40) else nil,
        list = if list then Core.utf8_cut(list, 200) else nil,
        action = action,
        arg = arg,
    }
end

-- A page of the app: its title, a line under it, its rows, and where B goes (nil = close).
export type Page = { title: string, subtitle: string, rows: { Row }, back: Row? }

function Core.main_rows(owned: number): { Row }
    local rows = {
        row(Core.tr("buy"), "shop", nil, Core.tr("models", #Core.CATALOG)),
        row(Core.tr("mine"), "owned", nil, tostring(owned), Core.tr("mine_n", owned)),
    }
    table.insert(rows, row(Core.tr("close"), "close"))
    return rows
end

function Core.main_page(owned: number): Page
    return { title = Core.tr("app"), subtitle = Core.tr("main_sub"), rows = Core.main_rows(owned), back = nil }
end

-- One row per catalog entry (as many as fit), then "Zurück".
function Core.shop_rows(catalog: { CatalogEntry }, show_prices: boolean): { Row }
    local rows = {}
    for i, e in catalog do
        if #rows >= Core.MAX_ROWS - 1 then
            break
        end
        local price = if show_prices then Core.format_price(e.price) else nil
        local name = Core.model_name(e.model) or e.name
        table.insert(rows, row(name, "buy", i, price, if price then name .. "  " .. price else nil))
    end
    table.insert(rows, row(Core.tr("back"), "main"))
    return rows
end

function Core.shop_page(catalog: { CatalogEntry }, show_prices: boolean, owned: number): Page
    return {
        title = Core.tr("buy"),
        subtitle = Core.tr("shop_sub", owned, Core.MAX_OWNED),
        rows = Core.shop_rows(catalog, show_prices),
        back = row(Core.tr("back"), "main"),
    }
end

-- Owned trailers, nearest first, as "name #id" with the distance on the right; then
-- "Zurück". The list menu gets no distance on purpose: VISE keeps every distinct text label
-- word set until the game exits (64 KiB), so changing words would use up that room.
function Core.owned_rows(trailers: { Trailer }, px: number, py: number): { Row }
    local sorted = table.clone(trailers)
    table.sort(sorted, function(a, b)
        return Core.dist2d(px, py, a.x, a.y) < Core.dist2d(px, py, b.x, b.y)
    end)
    local rows = {}
    for _, t in sorted do
        if #rows >= Core.MAX_ROWS - 1 then
            break
        end
        local name = Core.trailer_name(t) .. " #" .. tostring(t.id)
        table.insert(rows, row(name, "pick", t.id, Core.format_distance(Core.dist2d(px, py, t.x, t.y)), name))
    end
    table.insert(rows, row(Core.tr("back"), "main"))
    return rows
end

function Core.owned_page(trailers: { Trailer }, px: number, py: number): Page
    return {
        title = Core.tr("mine"),
        subtitle = Core.tr("owned_sub", #trailers, Core.MAX_OWNED),
        rows = Core.owned_rows(trailers, px, py),
        back = row(Core.tr("back"), "main"),
    }
end


function Core.trailer_rows(t: Trailer, near: boolean?): { Row }
    local rows = {
        row(Core.tr("deliver"), "deliver", t.id),
        -- 0.4.2: one press sets the game's waypoint on it (0.4.0 had a GPS route to switch on and off)
        row(Core.tr("route"), "route", t.id),
        row(Core.tr("sell"), "sell_ask", t.id),
    }
    -- 0.3.49: the trailer's own trunk (bags), when you stand at it
    if near then
        table.insert(rows, row(Core.tr("storage"), "storage", t.id))
    end
    table.insert(rows, row(Core.tr("back"), "owned"))
    return rows
end

function Core.trailer_page(t: Trailer, px: number, py: number, near: boolean?): Page
    return {
        title = Core.trailer_name(t) .. " #" .. tostring(t.id),
        subtitle = Core.tr("away", Core.format_distance(Core.dist2d(px, py, t.x, t.y))),
        rows = Core.trailer_rows(t, near),
        back = row(Core.tr("back"), "owned"),
    }
end

-- What one unit of each kind of goods in a stash bag is worth: the game's price at shop 0x79DA8F4D in
-- catalog_price_sp (0.3.61; the default shop 0x30AA1CF3 gave $30 for a bag the game values at $150).
-- Narcotics, jewelry, marked bills and the unnamed fourth kind.
Core.GOODS_PRICE = {
    [0x0C464432] = 1250, [0x0E75D177] = 700, [0x1447376B] = 560, [0x1E04E7AF] = 1250, [0x20B875FC] = 2800,
    [0x2344AD8C] = 150, [0x38AA25DF] = 1400, [0x446B2FFD] = 830, [0x4D394EFD] = 280, [0x661B9048] = 400,
    [0x700874C8] = 700, [0x849EFA14] = 450, [0x8F07F1C7] = 40, [0x8F9D8CFA] = 790, [0x961EDE90] = 60,
    [0x9E86B6B5] = 500, [0xA7F4187B] = 500, [0xB09043FB] = 230, [0xB6FB86ED] = 500, [0xB86E6A13] = 680,
    [0xBEFB879F] = 450, [0xC4068DE5] = 600, [0xC79E8AFA] = 30, [0xC7E59BAC] = 750, [0xCD1039BD] = 500,
    [0xD298FD10] = 900, [0xE60D02F5] = 1200, [0xED5FEE9F] = 980, [0xF0C21B48] = 150, [0xF7E34C21] = 60,
    [0xFAEF2A6A] = 140,
} :: { [number]: number }

-- The game's bag icon, as its own "Stow Stash Bags" text starts with it (0.3.61, 0.3.62)
Core.BAG_ICON = "~BLIP_CASH_BAG|COLOR_PERSONAL~"

-- The trailer's storage (0.3.49, 0.3.59): one row per bag in it ("Tasche nehmen ()"), then "Tasche lagern"
-- while you carry one and a space is free. From the phone a row back to the trailer's page; at the trailer
-- none (B closes it); an empty list there says so.
-- stored: what each bag in the trailer is worth; spaces: how many bags fit; carried: bags you carry
function Core.storage_rows(id: number, stored: { number }, spaces: number, carried: number, from_trunk: boolean?): { Row }
    local rows = {}
    for i, value in stored do
        if #rows >= Core.MAX_ROWS - 2 then
            break
        end
        local take = Core.tr("bag_take_v", Core.format_price(value))
        table.insert(rows, row(take, "bag_take", i, nil, Core.BAG_ICON .. take))
    end
    if carried > 0 and #stored < spaces then
        table.insert(rows, row(Core.tr("bag_put"), "bag_put", id, nil, Core.BAG_ICON .. Core.tr("bag_put")))
    end
    if not from_trunk then
        table.insert(rows, row(Core.tr("back"), "pick", id))
    elseif #rows == 0 then
        table.insert(rows, row(Core.tr("storage_empty"), "close"))
    end
    return rows
end

function Core.storage_page(t: Trailer, stored: { number }, spaces: number, carried: number, from_trunk: boolean?): Page
    return {
        title = Core.tr("storage") .. " – " .. Core.trailer_name(t) .. " #" .. tostring(t.id),
        subtitle = Core.tr("storage_sub", #stored, spaces),
        rows = Core.storage_rows(t.id, stored, spaces, carried, from_trunk),
        back = if from_trunk then row(Core.tr("close"), "close") else row(Core.tr("back"), "pick", t.id),
    }
end

-- What selling a trailer pays back (0.3.38): SELL_SHARE of its model's price, in whole dollars;
-- 0 for a model the catalog does not know.
Core.SELL_SHARE = 0.8
function Core.sell_price(t: Trailer): number
    local e = Core.catalog_entry(t.hash)
    return if e then math.floor(e.price * Core.SELL_SHARE) else 0
end

-- refund: what selling pays back (0 or nil: nothing, as before 0.3.38)
function Core.sell_rows(t: Trailer, refund: number?): { Row }
    local yes = if refund and refund > 0
        then Core.tr("sell_for", Core.format_price(refund))
        else Core.tr("sell_yes", Core.trailer_name(t))
    return {
        row(Core.tr("keep"), "pick", t.id),
        row(yes, "sell", t.id),
    }
end

function Core.sell_page(t: Trailer, refund: number?): Page
    return {
        title = Core.tr("sell_q"),
        subtitle = Core.tr("gone", Core.trailer_name(t), t.id),
        rows = Core.sell_rows(t, refund),
        back = row(Core.tr("keep"), "pick", t.id),
    }
end

-- The texts of rows for the game's list menu (ListMenu.open).
function Core.row_texts(rows: { Row }): { string }
    local out = {}
    for _, r in rows do
        table.insert(out, r.list or r.text)
    end
    return out
end

-- Which row a move of `delta` lands on (wraps around); 1 for an empty list.
function Core.move_selection(count: number, sel: number, delta: number): number
    if count <= 0 then
        return 1
    end
    return ((sel - 1 + delta) % count) + 1
end

-- The first row to draw so that `sel` is visible when `visible` rows fit.
function Core.scroll_for(sel: number, scroll: number, visible: number, count: number): number
    visible = math.max(1, visible)
    if sel <= scroll then
        scroll = sel - 1
    elseif sel > scroll + visible then
        scroll = sel - visible
    end
    return math.clamp(scroll, 0, math.max(0, count - visible))
end

return Core
