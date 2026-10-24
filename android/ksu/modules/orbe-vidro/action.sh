#!/system/bin/sh
# Botão "Ação" do ReSukiSU: troca o nível de transparência (médio → forte → leve → sem vidro)
D="${0%/*}"
case "$(sh "$D/vidro.sh" estado | cut -d' ' -f1)" in
    medio) n=forte ;; forte) n=leve ;; leve) n=nenhum ;; *) n=medio ;;
esac
sh "$D/vidro.sh" nivel $n
echo "Transparência dos blocos: $n"
