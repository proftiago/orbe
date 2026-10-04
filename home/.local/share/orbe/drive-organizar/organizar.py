"""Organização do Google Drive (04/10/2026) no método PARA:
01. Projetos · 02. Áreas · 03. Recursos · 04. Arquivo.
Só move e renomeia — nada é apagado. Cópias repetidas e pastas vazias ficam
onde estão e são listadas no fim, para o Tiago decidir.
Tudo fica em log.jsonl; desfazer.py volta ao estado anterior.
Ficam onde estão: Orbe (sincronização do sistema), Books (Moon+ Reader do
celular) e Play Books Notes (Google Play Livros).
  python3 organizar.py          simula (só mostra)
  python3 organizar.py --valer  faz
"""
import sys, gd

DRY = "--valer" not in sys.argv
ROOT = "0AByI_thxY80GUk9PVA"
_fake = 0
for_you = []          # o que fica para decidir (não é mexido)

def say(*a): print(("[simulação] " if DRY else "") + " ".join(str(x) for x in a))

def mkdir(parent, name):
    global _fake
    say("pasta:", name)
    if DRY or parent.startswith("NOVA"):
        if not parent.startswith("NOVA"):
            fid = gd.child(parent, name, True)
            if fid: return fid
        _fake += 1; return f"NOVA{_fake}"
    return gd.mkdir(parent, name)

def mv(fid, parent=None, name=None):
    f = gd.get(fid)
    say("mover:", f["name"], "→", (name or f["name"]), f"(em {parent})" if parent else "")
    if not DRY: gd.move(fid, parent, name)

def leave(fid, why):
    f = gd.get(fid)
    for_you.append(f"{f['name']}  —  {why}  [id {fid}]")

# ---------------------------------------------------------------- pastas principais
P01, P03, P04 = "1ANw8-u7ORmQmECAiY-_Bi00a4hwcJZRS", "1c45-sKueGAVeYqaLeb8glJNqt36ACZNM", "1MvyjWd2hveqWZ2mk90AUcDIxvCmlW7AJ"
P02 = "1cwEgyALpZ9z6RwOJAWhuBnc8N7l3gX9a"      # estava dentro de 03 por engano
mv(P01, None, "01. Projetos")
mv(P02, ROOT, "02. Áreas")
mv(P03, None, "03. Recursos")
mv(P04, None, "04. Arquivo")

# ---------------------------------------------------------------- 02. Áreas
FFA, FFP, PES = "1IuqutdquPRJTRayqSt0n7fqvm2hZkAoz", "1bhMlpIefRthI1kiMlDghfZVV4eM9DtXZ", "1azxkPws7TDu7D1Htamtxm6WdvIW523GR"
mv(FFA, None, "Fast Fluent - Administrativo")
mv(FFP, None, "Fast Fluent - Pedagógico")
mv("1Md2lbsy_t5yEk-9nO8nhg5rTBdFdj7Fq", None, "Financeiro (pagamentos)")
mv("1qDJ6wFmEW4VDQ25FGCV7VqOpC9I_Kk65", None, "Jurídico (contratos)")
MKT = "1-coVJlb0jJr0khsbBEGql1fChw9lUEPO"; mv(MKT, None, "Marketing")
mv("1GhDuIls5McxxGu524rCw8u4Oxjsx_LWB", None, "Espanhol")
ING = "1tcv9mc09BghezATMgD-bvKwmPK6IsOBg"; mv(ING, None, "Inglês")
mv("1ygSX1ptDyKUyqO1f_cAD5bGIrKaLyap7", None, "Metodologia (Natural Method)")
mv("1sFd6rMGSUUsBPw9HcTqag5Wp13EzRJbd", None, "Finanças")
mv("1X2oeAD5qJRnVXsDTITLrTaenbQG69sTe", None, "Linux")
mv("1gUQ7rnyPHvpvKvYegCwk4pO4N40GQBvW", None, "Saúde e treinos")

ALU = mkdir(P02, "Alunos particulares")
ANA, ARTUR, IGOR, LAIS = (mkdir(ALU, n) for n in ("Ana", "Artur", "Igor", "Laís"))
I6, I7, I8, ICONV = (mkdir(ING, n) for n in ("6º ano", "7º ano", "8º ano", "Conversação e avançado"))
GEO = mkdir(FFP, "Geografia bilíngue - 7º ano")
CONT = mkdir(FFA, "Alunos e contatos")
SIS = mkdir(FFA, "Sistemas")
mv("1AhuvOBMM4XqoVmrpyczDhqb1KCCqqwAW", FFA, "Certificados")

# Alunos particulares
mv("145Tiu1r8r9toaxp4wvZExbAKimD_NJq3", ANA, "Fast Fluent - Caderno da Aluna - Ana - 7º ano 2ª etapa.pdf")
mv("1ofzS0egW3Vvv0K-TGxO6Z1Gwm97N3-uD", ARTUR, "Fast Fluent - Apostila do Aluno - Artur.pdf")
mv("1tu3F_vbvl8Z1i0silEcCHZh9ghsqPIh9", IGOR, "Geografia - Caderno do Aluno - Igor - 7º ano 3ª etapa.pdf")
mv("1YOFv-HyhGetfOmbMsFQOIHtNLBNsJCmE", IGOR, "Fast Fluent - Caderno do Aluno - Igor - 7º ano Santo Agostinho.pdf")
mv("1_BYHctJiO_CzTI4wBkqhcw-25eABf0_s", IGOR, "Santo Agostinho - Revision Exercises (foto 1).jpg")
mv("1BHHq3tuSA-BUq5WnKzj79GhLcPLzmqT8", IGOR, "Santo Agostinho - Revision Exercises (foto 2).jpg")
mv("1HmY2xi7ByBcZh90rGO3nAR8YY0K9oxen", LAIS, "Caderno do Aluno - Passive Voice.pdf")
mv("1l1EymCYsIa6cet3tlrjjlouROkabGuWp", LAIS, "Caderno do Aluno - Perfect Tenses, Conditionals e Future Forms.pdf")
mv("1kAAozqULztvDS-lhkq0N-nAnFlsESMUm", LAIS, "Caderno do Aluno - Revisão Geral e Teste Final.pdf")
mv("1Z-m7kECJcARMSNyXwiwmr03MUZB8U1gg", LAIS, "Caderno do Professor (com gabarito) - Passive Voice.pdf")
mv("1JGY7Kt1r4a1ts3HCwnYGCuQdYfGEdi2N", LAIS, "Caderno do Professor (com gabarito) - Perfect Tenses, Conditionals e Future Forms.pdf")
mv("19rmzNywSyxTH3WWmD6AMp6NOYG3uFLrS", LAIS, "Caderno do Professor (com gabarito) - Revisão Geral e Teste Final.pdf")
mv("1MCxuAbf49Aobbeeg4D-gtR4obkdSOPfo19Pb0UFMOks", LAIS, "Slides - Perfect Tenses, Conditionals e Future Forms")
mv("1oKzvfjORl0UiBbMzJ8-Et9D_0Q-ViFPOOXEFvRt0IZs", LAIS, "Slides - Revisão Geral e Simulado Completo")
# Cópias idênticas (conferido): ficam na raiz para você decidir
leave("1aV-HoEWBT2PERMamGo5zME9bINuMhj9G", "cópia idêntica (mesmo MD5) da que foi para Alunos particulares/Laís")
leave("1xk4Ugy6WSZu1yQSjpmFx7jhDH5TbwwqI", "cópia idêntica (mesmo MD5) da que foi para Alunos particulares/Laís")
leave("1JtAhX57btFF49LA5cr80k38E-Nt8UH_8", "cópia idêntica (mesmo MD5) da que foi para Alunos particulares/Laís")
leave("1FIjb6YBjjyxrFbFbhJSaXraxhYIVYQoMndvZ9oMEmMs", "cópia idêntica (mesmo texto) da que foi para Alunos particulares/Laís")
leave("1HzFFNz_CDu--ya2hLTBUE13i_WKeKWqKtXRu6D7OOsQ", "cópia idêntica (mesmo texto) da que foi para Inglês/Conversação e avançado")

# Inglês por série
mv("1Rfjc8JGXZ5hjSnH3Huhb_H9wcbPMsS2eAKis5u0FMv8", I6, "2nd Trimester Review - Time Zones 1 (120 min)")
mv("12Fr6B46gyKzpY7qyMKhYC6NQzlh_5F1LOICyRyYlZ70", I6)
mv("1swlInoJFo1t4VW7SSGWEhj4pyxJv5Z-_73-gj435wDk", I6)
mv("1sf-0wwy-7t7t9nWzk5VxUd6-sndbnvghXhltJmRnpHI", I7, "Past Habits - Simple Past, Used to e Would (90 min)")
mv("1G6HGSgrKeQTKJwYb1M9Ym1-TeCRSmAYiZqhHIpmF9uw", I7, "Past Habits - Masterclass estendida com exercícios (90 min)")
mv("18iZtYMQCj_tN_4j5ExqEoFUrjFluuab1HsYkiUZiVlo", I7, "Past Habits - Talking About the Past")
mv("1rE6wkdOrsDWtQ_NHusIbDpLLQ4_Ep0OPkGYfp_S2D7U", I7, "Exam Prep - Revisão para a prova de 03-09-2026")
mv("1icQblfeK-iWg0rciHjza_2uAHXbhx08ySdofEjEAoLM", I7, "Articles - A, An, The")
mv("1GEy1m2b_brDZzwDyPLWwUNQ4v8qK7UoBVn7PgTNzGJc", I7, "Articles - Prática avançada (zero article)")
mv("1LRGoG9c7hZNPXr_FfZ3xi6ePUFYgHk9WNTjdDhiLXmc", I7, "Modal Verbs")
mv("1UaQww9qxBxCSfUM3ZJp-GZNreiKX0dSmYHlm_o73pso", I7, "Modal Verbs - Prática estendida")
mv("1Voh4TnDVJjjUxFxvIkWgaDF5eOZGjViqSLEMhWJSH28", I7, "Modelo de trabalho escolar - Gato, o animal de estimação ideal")
mv("1uFGtIQO2mL38zf94KRT1pp0oTNYoYQhjkryiZx7uTt8", I8, "Grammar Deep Dive - Unit 6 (Passados e Condicionais)")
mv("1G3pZz98ClvOTJPUdjM6nXhMTJQ3OwHq3VxX-3FlmhJw", I8, "English Masterclass")
mv("1B3gum2bNMrLRE5wSkJX8fZPVJOMNjwb09S8euzh2Ets", I8, "Colégio Cruzeiro - Aula de Revisão (versão 1)")
mv("1lD8T03AKT8vCZeTGYRZnXhXUBV7x7VK86GP9ZNTzitE", I8, "Colégio Cruzeiro - Aula de Revisão (versão 2, interativa)")
mv("1cJ2D_NxqmCrklqNSRYonAPm_Bv_yoytMgK-9TztjwWw", I8, "Colégio Cruzeiro - Prova Green 2º tri (limpa)")
mv("1d6IFYFrWk7EkD4m9jri4RjBywBOPUW-l", I8, "Colégio Cruzeiro - Teste Green 2º tri 2025.pdf")
mv("1jhc1AYaX5prp2Gyn4P7D9CBFrBA6NJK5swuWJNJZSxs", I8, "English Test Prep - 2º trimestre (120 min)")
mv("1UElRBrcatxmvMToJGQoVt0HBMzJ799_u8TBGVWxvUQU", I8, "Present Perfect - Comprehensive Lesson (versão 1)")
mv("1RGmcbRrpfse2Mcc1WGpwS0tmC0DHoRkfbFAjehHNONg", I8, "Present Perfect - Comprehensive Lesson (versão 2)")
mv("11Cs_IMU7TuEEKNYoACIXSHb3fnoY3EGjTWnSbNCChjo", I8, "Present Perfect - Comprehensive Mastery")
mv("1m5hBH0jNKv30x3OP8iRzpzdYHKhMfNQUKsSD8guqFac", I8, "Present Perfect - & Past Participle Mastery")
mv("1DlQK-G0giOdFL-z0RE4PmA0qX2tcQyFbBa4Kxky6dr0", I8, "Present Perfect - Mastery")
mv("1kPF5sRc5oA17-FMfhW8e0lv_PMHtnaexpky07sN_194", I8, "Exercício - Verbos irregulares (V1, V2, V3)")
mv("19m30JglvIA3m5xqMC0fTZFUWZhGkMpy397firfs9atA", ICONV, "Adventure Quest - The Island")
mv("1wUw8g_YfnMxPzpVEq7dbbVJa42TUnP2Gp1HZHP3bkLQ", ICONV, "Aulão de Inglês - Advanced Level")
mv("1evE1ivQ0J9pNQrCajsn8oGJKf14rzcebUB1Th03Cut4", ICONV, "Aulão de Inglês - Advanced Level (expandido)")
mv("1KkXLwNM_YLQre0MzabiqtPNexzp_onrhNE8sOBDIxvM", ICONV, "Cardiac Mysteries - aula para cardiologista (C1)")
mv("10kFd14CjfW04boX1ePMehInI-agNOZg5hH0k_oqRMn8", ICONV, "Structural Mysteries - aula para engenheiro (B2)")
mv("1mccWlBsgrQRgchze8IZWDS0CazpljV02", ICONV, "Cold vs Flu")
mv("1s2RmoHF0ZS7cVFbYKCqgve5-hawFK5GSiPlFMI_LfO8", ICONV, "Cold vs Flu (expandida)")

# Geografia
mv("1RKIC-NXXLjPBDB0p8gFdJHRL9DXgqYdHMZgxPckCgR4", GEO, "Geography Review - expandida")
mv("1YUcug07YuVZDJRHy1HK69URn_SgqadbM6t0Igvc2ctA", GEO, "Geography Masterclass - Revisão")
mv("1EbL0u4mDTvuoQO6swC3gKBjQrtMnm2NG", GEO, "Geography - Brazil and the Slave Trade")
mv("10mETfw7suYRfgmDv0gGVPFjFNGNFlPhOWiHaX3oJVW0", GEO, "Meta 10 - Guia de Estudos")
mv("1aMDw1y7CmL1GB5D6-2SxHfUAIrW258CvJ1YMkFbPOc0", GEO, "Meta 10 - Slides (3 horas)")
mv("1xWhaTbk-VXpkaE5-Z9Bg_OiSiVzgxzCqnCTQ6zsosAU", GEO, "Study Guide (Full English)")
mv("1DE2gNq4ZoVyTKyVHJUiNWHYuAjDmLAfl", GEO, "Review - Traditional Communities (p. 226).pdf")

# Administrativo
mv("1bHWFe-HrPzYqFyCzZ181Mvz1TvzS2ifGSW2lDOvA0hA", CONT, "Lista de contatos")
mv("10t-5U-YuCoGSzgNC2xc1xoBciJ-y9iZYYeUlyoGuN7E", CONT, "Leads (consolidado)")
mv("18KE2sJQeCMdX1uLk23Ga-KqSUSkedHuQerzc3UUlwtk", CONT, "Alunos e responsáveis (telefones)")
mv("1vTppHxATC9S24Z68AJ48f9t8F-DWCoUYxPBlR0GjgZQ", CONT, "Contatos - lista completa (nome e telefone)")
mv("1Fa5odiy_ZZbfNcG77uJQMfxYQw6FLEnT0-dKoKUSX30", CONT, "Acessos dos alunos à plataforma (logins)")
mv("1OIBociz-kVXFN7_tdiPwqppZ0o8dEiTv", MKT, "Logo Fast Fluent.jpg")
mv("1Y5Uj-AD_dMu8U1--UeEWwnH2EIwRX0uCtK4zk1HGHvc", MKT, "Apresentação Fast Fluent")
mv("1dKGvLECCZqe7YJ5i8X8EHd1dMpalpQiO", SIS, "Fast Fluent OS (app Android).apk")

# Pessoal
mv("16WB9qfhaBRVgVNZoQlV7ULrXzpXTej7KHwkA97pSwXM", PES, "Ranking de títulos dos clubes brasileiros")

# ---------------------------------------------------------------- 01. Projetos
mv("1S9x2u54Xuvbyp_iS7J_fJaTEOtONGqNJ", None, "Vanessa Manager v2")
leave("1M92xkT6LPOkAogAtwZWwRKGXrGJyWkdT", "pasta vazia em 01. Projetos (campanha de maio já passou)")
leave("1HwPCypAPyUqZrV2zffLLAMHMWJBp4kSf", "pasta vazia em 01. Projetos (alunos agora em 02. Áreas/Alunos particulares)")
INFRA = gd.child(P01, "04. Infra/Setup_Hyprland_Config_Final", True)
mv(INFRA, P04, "Linux IrajuArch - configurações e backups (2026)")
mv("1BQpSTfKTvkgImkO-6tTT9mSbcS5HODoh", P04, "Park Education (2021-2023)")
leave("1GVeFcF9ArqgOeJeFr7PfaBMwOnKa5Fqi", "pasta vazia em 01. Projetos (o conteúdo foi para 04. Arquivo/Park Education)")

# ---------------------------------------------------------------- 03. Recursos
mv("1-E4hy89y4Woy51nhyEFccksTWNJSjqli", None, "Cursos - Python e Streamlit")
mv("1ewkePM11BVzA6FwwCMWSZLv1jd7AfgYG", None, "Design - Temas Catppuccin")
mv("1aGKiqkO8tuvBSmX2J5cKAFg_Z5NA7YXe", None, "Estudos - Geografia")
mv("1svBtbh_IdiVdjQjufhMofvx8Cb1hlNdg", None, "Leitura - Produtividade (GTD)")
LIV = mkdir(P03, "Livros")
EBOOKS = "1KziAh9jGg-D2kDmrVtGR6YINjga2JzK0"
DUP = "1ndkiYRvYKjxjeqm8u00S5ScPidb-AOBS"
sangue = [gd.call("GET", f"{gd.API}/{i}?fields=md5Checksum")["md5Checksum"] for i in ("1vJaLae_XcHLmzwTlt67vzfWGKc2MaORc", DUP)]
for f in gd.children(EBOOKS):
    if f["id"] == DUP and sangue[0] == sangue[1]:
        leave(DUP, "cópia idêntica (mesmo MD5) de um livro que foi para 03. Recursos/Livros"); continue
    if f["id"] == "1-ZRF4cD_755HE063MGK8d5L8SZJfkKh0":
        mv(f["id"], LIV, "Advanced Grammar in Use (3rd edition) - Martin Hewings.pdf"); continue
    name = " ".join(f["name"].split()).replace(" (1).epub", ".epub").replace(" (2).pdf", ".pdf")
    mv(f["id"], LIV, name)
leave(EBOOKS, "a 2ª pasta \"Books\" (os livros foram para 03. Recursos/Livros; a outra \"Books\" é do Moon+ Reader e fica)")
mv("1nS42v5c2foFDlKugTawMJNcMJrjfOllb", P03, "ROMs Android")
JOG = mkdir(P03, "Jogos")
mv("1-ErxCUKwiEHEfxx3abcd4ZWcdrIOBnlr", JOG)

# ---------------------------------------------------------------- 04. Arquivo
mv("1dAGWSZzG8AkzqIsLaviwuOLVNLzySz04", None, "Documentos antigos da escola")
y2025 = "1aVAU_5S3ZJ67IcnqxhSmVNAc1u7aP9Bt"
mv(y2025, P04, "2025")
for f in ([] if DRY else gd.children("1QLtIiPdUco_ApwAe4CrqFb0GxMGXYxGl")):
    mv(f["id"], y2025)
if DRY: say("mover: relatorio_nivel_alunos_cefr.docx → 2025")
leave("1QLtIiPdUco_ApwAe4CrqFb0GxMGXYxGl", "pasta vazia em 04. Arquivo (o conteúdo foi para 04. Arquivo/2025)")
leave("1avJiJnrV4sEbRothmRRNEG0UB6jNXFKg", "pasta vazia em 04. Arquivo")
BKP = mkdir(P04, "Backups")
mv("1rqI59H7qsEYbIjIWDit7jqrnmMGkuFsF", BKP, "Backup antes do Pop!_OS.zip")
mv("1fIluS5rCNqgZ2OqwuLWP2s5CBboCa-Ip", BKP, "JeradOps (banco de dados)")
mv("1iMvGTeirSi6YzPQQI1gqh9bT7CSukY_Q", P04, "Obsidian (notas antigas)")

# ---------------------------------------------------------------- raiz: pastas vazias
leave("1QSOjlOC3QJGP9bcmwhNy03_NtRzv4ga9", "pasta vazia na raiz")
leave("1N-WBd53qS_lQP5soRWSSQ0XyJ1cYYzW6", "pasta na raiz só com pastas vazias")
leave("1sGLG4ikN7CgGI-iNj20Cell-4LmhtALg", "pasta vazia na raiz (lixeira do Linux, criada pela montagem)")

print("\nPara você decidir (não foi mexido):")
for l in for_you: print("  -", l)
say("pronto")
