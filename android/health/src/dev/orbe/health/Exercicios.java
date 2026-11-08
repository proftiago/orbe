package dev.orbe.health;

import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

// Catálogo de exercícios de força: "nome|grupo|equipamento". Os grupos são os
// mesmos do frescor muscular (Forca.GRUPOS).
final class Exercicios {
    static final String[] LISTA = {
        // Peito
        "Supino reto com barra|Peito|Barra", "Supino reto com halteres|Peito|Halteres", "Supino inclinado com barra|Peito|Barra",
        "Supino inclinado com halteres|Peito|Halteres", "Supino declinado com barra|Peito|Barra", "Supino no chão com halteres|Peito|Halteres",
        "Supino na máquina|Peito|Máquina", "Crucifixo com halteres|Peito|Halteres", "Crucifixo inclinado|Peito|Halteres",
        "Crucifixo na máquina (peck deck)|Peito|Máquina", "Crossover na polia|Peito|Polia", "Flexão de braço|Peito|Peso corporal",
        "Flexão inclinada|Peito|Peso corporal", "Flexão declinada|Peito|Peso corporal", "Flexão com joelhos|Peito|Peso corporal",
        "Mergulho nas paralelas|Peito|Peso corporal", "Pullover com halter|Peito|Halteres", "Supino com elástico|Peito|Elástico",
        // Costas
        "Barra fixa|Costas|Peso corporal", "Barra fixa supinada|Costas|Peso corporal", "Puxada frontal|Costas|Polia",
        "Puxada com triângulo|Costas|Polia", "Remada curvada com barra|Costas|Barra", "Remada curvada com halteres|Costas|Halteres",
        "Remada unilateral com halter|Costas|Halteres", "Remada baixa na polia|Costas|Polia", "Remada cavalinho|Costas|Barra",
        "Remada na máquina|Costas|Máquina", "Remada invertida|Costas|Peso corporal", "Levantamento terra|Costas|Barra",
        "Pulldown com braços estendidos|Costas|Polia", "Remada com elástico|Costas|Elástico", "Hiperextensão lombar|Costas|Peso corporal",
        "Encolhimento com halteres|Costas|Halteres", "Encolhimento com barra|Costas|Barra", "Superman|Costas|Peso corporal",
        // Ombros
        "Desenvolvimento com barra|Ombros|Barra", "Desenvolvimento com halteres|Ombros|Halteres", "Desenvolvimento Arnold|Ombros|Halteres",
        "Desenvolvimento na máquina|Ombros|Máquina", "Elevação lateral|Ombros|Halteres", "Elevação lateral na polia|Ombros|Polia",
        "Elevação frontal|Ombros|Halteres", "Crucifixo invertido|Ombros|Halteres", "Face pull|Ombros|Polia",
        "Remada alta|Ombros|Barra", "Elevação lateral com elástico|Ombros|Elástico", "Flexão pike|Ombros|Peso corporal",
        "Desenvolvimento com kettlebell|Ombros|Kettlebell",
        // Braços
        "Rosca direta com barra|Braços|Barra", "Rosca direta com halteres|Braços|Halteres", "Rosca alternada|Braços|Halteres",
        "Rosca martelo|Braços|Halteres", "Rosca concentrada|Braços|Halteres", "Rosca Scott|Braços|Barra", "Rosca na polia|Braços|Polia",
        "Rosca com elástico|Braços|Elástico", "Rosca inclinada|Braços|Halteres", "Tríceps testa|Braços|Barra", "Tríceps francês|Braços|Halteres",
        "Tríceps na polia (corda)|Braços|Polia", "Tríceps na polia (barra)|Braços|Polia", "Tríceps coice|Braços|Halteres",
        "Tríceps banco|Braços|Peso corporal", "Supino fechado|Braços|Barra", "Flexão diamante|Braços|Peso corporal",
        "Tríceps com elástico|Braços|Elástico", "Rosca punho|Braços|Halteres", "Rosca inversa|Braços|Barra",
        // Pernas
        "Agachamento livre|Pernas|Barra", "Agachamento frontal|Pernas|Barra", "Agachamento goblet|Pernas|Halteres",
        "Agachamento com halteres|Pernas|Halteres", "Agachamento no smith|Pernas|Máquina", "Agachamento sumô|Pernas|Halteres",
        "Agachamento búlgaro|Pernas|Halteres", "Agachamento livre sem peso|Pernas|Peso corporal", "Agachamento com salto|Pernas|Peso corporal",
        "Leg press|Pernas|Máquina", "Hack squat|Pernas|Máquina", "Cadeira extensora|Pernas|Máquina", "Mesa flexora|Pernas|Máquina",
        "Cadeira flexora|Pernas|Máquina", "Stiff com barra|Pernas|Barra", "Stiff com halteres|Pernas|Halteres",
        "Levantamento terra romeno|Pernas|Barra", "Avanço (passada)|Pernas|Halteres", "Avanço sem peso|Pernas|Peso corporal",
        "Avanço reverso|Pernas|Halteres", "Subida no banco|Pernas|Halteres", "Panturrilha em pé|Pernas|Máquina",
        "Panturrilha sentado|Pernas|Máquina", "Panturrilha com halteres|Pernas|Halteres", "Panturrilha unilateral|Pernas|Peso corporal",
        "Cadeira adutora|Pernas|Máquina", "Agachamento com kettlebell|Pernas|Kettlebell", "Wall sit (cadeirinha)|Pernas|Peso corporal",
        "Nordic curl|Pernas|Peso corporal", "Agachamento com elástico|Pernas|Elástico",
        // Glúteos
        "Elevação de quadril com barra|Glúteos|Barra", "Elevação de quadril com halter|Glúteos|Halteres", "Ponte de glúteo|Glúteos|Peso corporal",
        "Ponte unilateral|Glúteos|Peso corporal", "Cadeira abdutora|Glúteos|Máquina", "Coice na polia|Glúteos|Polia",
        "Abdução com elástico|Glúteos|Elástico", "Coice de quatro|Glúteos|Peso corporal", "Kettlebell swing|Glúteos|Kettlebell",
        "Good morning|Glúteos|Barra", "Elevação pélvica na máquina|Glúteos|Máquina", "Caminhada lateral com elástico|Glúteos|Elástico",
        // Core
        "Prancha|Core|Peso corporal", "Prancha lateral|Core|Peso corporal", "Abdominal crunch|Core|Peso corporal",
        "Abdominal infra|Core|Peso corporal", "Elevação de pernas na barra|Core|Peso corporal", "Abdominal bicicleta|Core|Peso corporal",
        "Russian twist|Core|Halteres", "Dead bug|Core|Peso corporal", "Bird dog|Core|Peso corporal", "Mountain climber|Core|Peso corporal",
        "Abdominal na polia|Core|Polia", "Roda abdominal|Core|Peso corporal", "Pallof press|Core|Polia", "Hollow hold|Core|Peso corporal",
        "Abdominal remador|Core|Peso corporal", "Farmer walk (carregada)|Core|Halteres", "Woodchopper na polia|Core|Polia",
        "Prancha com toque no ombro|Core|Peso corporal",
        // Corpo todo / funcionais
        "Burpee|Pernas|Peso corporal", "Thruster com halteres|Pernas|Halteres", "Clean com kettlebell|Glúteos|Kettlebell",
        "Arranco com halter|Ombros|Halteres", "Turkish get-up|Core|Kettlebell", "Polichinelo|Pernas|Peso corporal",
        "Pular corda|Pernas|Peso corporal", "Remo ergômetro|Costas|Máquina",
        // Variações com o nome usado nas academias (plano FST-7)
        "Rosca Scott unilateral|Braços|Halteres", "Rosca direta com barra W|Braços|Barra", "Tríceps testa na polia com barra V|Braços|Polia",
        "Tríceps na paralela (máquina)|Braços|Máquina", "Tríceps coice com corda na polia|Braços|Polia", "Agachamento hack|Pernas|Máquina",
        "Leg press 45°|Pernas|Máquina", "Abdominal elevação de pernas na paralela|Core|Peso corporal", "Abdominal ajoelhado no crossover|Core|Polia",
        "Crucifixo reto na máquina|Peito|Máquina", "Supino reto sentado na máquina|Peito|Máquina", "Crucifixo declinado no crossover|Peito|Polia",
        "Puxada supinada fechada|Costas|Polia", "Remada curvada pronada com barra|Costas|Barra", "Remada baixa com triângulo|Costas|Polia",
        "Desenvolvimento sentado no smith|Ombros|Máquina", "Elevação frontal com rotação|Ombros|Halteres", "Elevação lateral sentado|Ombros|Halteres",
        // Séries de velocidade do PHAT (nome próprio para não misturar a carga com as séries de força)
        "Remada curvada com barra (velocidade)|Costas|Barra", "Agachamento livre (velocidade)|Pernas|Barra", "Supino reto com halteres (velocidade)|Peito|Halteres",
        "Remada apoiada no banco inclinado|Costas|Halteres",
    };

    static String nome(String e) { return e.split("\\|")[0]; }
    static String grupo(String e) { return e.split("\\|")[1]; }
    static String equipamento(String e) { return e.split("\\|")[2]; }

    static String grupoDe(String nome) {
        for (String e : LISTA) if (nome(e).equals(nome)) return grupo(e);
        return "Core";
    }

    // Peso corporal: anota repetições (carga opcional, como lastro)
    static boolean semCarga(String nome) {
        for (String e : LISTA) if (nome(e).equals(nome)) return equipamento(e).equals("Peso corporal");
        return false;
    }

    static List<String> buscar(String termo, String grupo) {
        String t = termo == null ? "" : semAcento(termo.toLowerCase(Locale.ROOT).trim());
        List<String> r = new ArrayList<>();
        for (String e : LISTA) {
            if (grupo != null && !grupo(e).equals(grupo)) continue;
            if (!t.isEmpty() && !semAcento(e.toLowerCase(Locale.ROOT)).contains(t)) continue;
            r.add(e);
        }
        return r;
    }

    static String semAcento(String s) {
        return java.text.Normalizer.normalize(s, java.text.Normalizer.Form.NFD).replaceAll("\\p{M}", "");
    }
}
