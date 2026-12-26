import json,re
N=json.load(open('/home/claude/t/nomi/nomi.json'))
src=open('/home/claude/league-manager/sql/01_fondamenta.sql').read()
i=src.index('create or replace function public.lm_dati_paese');j=src.index('end $$;',i)+len('end $$;')
fn=src[i:j]
q=lambda L:'array['+','.join("'"+x.replace("'","''")+"'" for x in L)+']'
order=['it','en','es','de','fr'];k=[0]
def rep(m):
    r='citta := '+q(N[order[k[0]]])+';'; k[0]+=1; return r
fn=re.sub(r"citta := array\[[^\]]*\];",rep,fn)
assert k[0]==5
old="array['Serie A','Serie B','Serie C','Serie D','Eccellenza','Promozione','Prima Categoria']"
assert old in fn
fn=fn.replace(old,"array['Lega Élite','Lega Cadetta','Lega Nazionale','Lega Interregionale','Lega Regionale d''Oro','Lega Regionale','Lega Provinciale']")
fam=[('Francesco','Totti'),('Alessandro','Del Piero'),('Paolo','Maldini'),('Roberto','Baggio'),('Gianluigi','Buffon'),('Andrea','Pirlo'),('Fabio','Cannavaro'),('Franco','Baresi'),('Alessandro','Nesta'),('Gennaro','Gattuso'),('Daniele','De Rossi'),('Christian','Vieri'),('Filippo','Inzaghi'),('Alessandro','Costacurta'),('Giorgio','Chiellini'),('Leonardo','Bonucci'),('Lorenzo','Insigne'),('Marco','Verratti'),('Ciro','Immobile'),('Federico','Chiesa'),('Nicolò','Barella'),('Gianluigi','Donnarumma'),('Sandro','Tonali'),('Lionel','Messi'),('Cristiano','Ronaldo'),('Kylian','Mbappé'),('Erling','Haaland'),('Zinedine','Zidane'),('Thierry','Henry'),('David','Beckham'),('Wayne','Rooney'),('Steven','Gerrard'),('Frank','Lampard'),('Harry','Kane'),('Andrés','Iniesta'),('Sergio','Ramos'),('Iker','Casillas'),('Fernando','Torres'),('Manuel','Neuer'),('Thomas','Müller'),('Toni','Kroos'),('Philipp','Lahm'),('Miroslav','Klose'),('Antoine','Griezmann'),('Paul','Pogba'),('Karim','Benzema'),('Michel','Platini'),('Diego','Maradona'),('Marco','Van Basten'),('Ruud','Gullit'),('Luka','Modrić'),('Jude','Bellingham'),('Lamine','Yamal'),('Kevin','De Bruyne'),('Mohamed','Salah'),('Gianni','Rivera'),('Dino','Zoff'),('Luigi','Riva'),('Giuseppe','Meazza'),('Javier','Zanetti'),('Andriy','Shevchenko'),('Zlatan','Ibrahimović'),('Paulo','Dybala'),('Lautaro','Martínez'),('Victor','Osimhen'),('Khvicha','Kvaratskhelia'),('Rafael','Leão'),('Roberto','Mancini'),('Gianluca','Vialli'),('Alessandro','Altobelli'),('Paolo','Rossi'),('Marco','Tardelli'),('Bruno','Conti'),('Giuseppe','Bergomi'),('Walter','Zenga'),('Antonio','Cassano'),('Mario','Balotelli'),('Gigi','Riva'),('Luca','Toni'),('Alberto','Gilardino'),('Fabio','Grosso'),('Marco','Materazzi'),('Simone','Inzaghi'),('Antonio','Conte'),('Carlo','Ancelotti')]
famv=','.join("('%s','%s')"%(a.replace("'","''"),b.replace("'","''")) for a,b in fam)
body=open('/home/claude/t/nomi/28_tpl.sql').read()
body=body.replace('@FN@',fn).replace('@FAM@',famv)
for p in order: body=body.replace('@'+p.upper()+'@',q(N[p]))
open('/home/claude/league-manager/sql/28_nomi.sql','w').write(body)
print('ok',len(body))
