# nazioni nuove trovate nel file FC 27: nome italiano -> codice FIFA; e voci da aggiungere a NAZ
NOMI = {'Inghilterra':'ENG','Scozia':'SCO','Galles':'WAL','Irlanda del Nord':'NIR','Curaçao':'CUW','Arabia Saudita':'KSA',
 'Bielorussia':'BLR','Bolivia':'BOL','Burundi':'BDI','Ciad':'TCD','Cina':'CHN','Costa Rica':'CRC','Emirati Arabi Uniti':'UAE',
 'Filippine':'PHI','Giordania':'JOR','Grenada':'GRN','Guyana':'GUY','Haiti':'HAI','Honduras':'HON','Iraq':'IRQ','Kenia':'KEN',
 'Libano':'LBN','Liberia':'LBR','Libia':'LBY','Liechtenstein':'LIE','Malawi':'MWI','Mauritius':'MRI','Mozambico':'MOZ',
 'Pakistan':'PAK','Palestina':'PLE','Panama':'PAN','Portorico':'PUR','Rep. Centrafr.':'CTA','Ruanda':'RWA',
 'Sao Tomè e Principe':'STP','Sierra Leone':'SLE','Siria':'SYR','Somalia':'SOM','St Kitts e Nevis':'SKN','Sudafrica':'RSA',
 'Tanzania':'TAN','Thailandia':'THA','Uganda':'UGA','Uzbekistan':'UZB','Zimbabwe':'ZIM'}
ISO2 = {'ENG': 'ENG', 'SCO': 'SCO', 'WAL': 'WAL', 'NIR': 'NIR', 'CUW': 'CW', 'KSA': 'SA', 'BLR': 'BY', 'BOL': 'BO', 'BDI': 'BI', 'TCD': 'TD', 'CHN': 'CN', 'CRC': 'CR', 'UAE': 'AE', 'PHI': 'PH', 'JOR': 'JO', 'GRN': 'GD', 'GUY': 'GY', 'HAI': 'HT', 'HON': 'HN', 'IRQ': 'IQ', 'KEN': 'KE', 'LBN': 'LB', 'LBR': 'LR', 'LBY': 'LY', 'LIE': 'LI', 'MWI': 'MW', 'MRI': 'MU', 'MOZ': 'MZ', 'PAK': 'PK', 'PLE': 'PS', 'PAN': 'PA', 'PUR': 'PR', 'CTA': 'CF', 'RWA': 'RW', 'STP': 'ST', 'SLE': 'SL', 'SYR': 'SY', 'SOM': 'SO', 'SKN': 'KN', 'RSA': 'ZA', 'TAN': 'TZ', 'THA': 'TH', 'UGA': 'UG', 'UZB': 'UZ', 'ZIM': 'ZW'}
NOMI['Afghanistan'] = 'AFG'; ISO2['AFG'] = 'AF'
NOMI['Andorra'] = 'AND'; ISO2['AND'] = 'AD'
NOMI['Antigua e Barbuda'] = 'ATG'; ISO2['ATG'] = 'AG'
NOMI['Bangladesh'] = 'BAN'; ISO2['BAN'] = 'BD'
NOMI['Barbados'] = 'BRB'; ISO2['BRB'] = 'BB'
NOMI['Bermuda'] = 'BER'; ISO2['BER'] = 'BM'
NOMI['Dominica'] = 'DMA'; ISO2['DMA'] = 'DM'
NOMI['Kazakistan'] = 'KAZ'; ISO2['KAZ'] = 'KZ'
NOMI['Montserrat'] = 'MSR'; ISO2['MSR'] = 'MS'
NOMI['Namibia'] = 'NAM'; ISO2['NAM'] = 'NA'
NOMI['Oman'] = 'OMA'; ISO2['OMA'] = 'OM'
NOMI['Qatar'] = 'QAT'; ISO2['QAT'] = 'QA'
NOMI['Sri Lanka'] = 'SRI'; ISO2['SRI'] = 'LK'
NOMI['St Lucia'] = 'LCA'; ISO2['LCA'] = 'LC'
NOMI['Turks e Caicos'] = 'TCA'; ISO2['TCA'] = 'TC'
for _n, _c in NOMI.items(): NAZ.setdefault(_c, (ISO2[_c].lower() if _c not in ('ENG','SCO','WAL','NIR') else {'ENG':'en','SCO':'sco','WAL':'wal','NIR':'nir'}[_c], _n, ISO2[_c]))
