extends RefCounted

# Own UI copy. Source art, field metrics, catalog names and English runs stay in the bundle.
const MESSAGES := {
	"Units":"Unidades", "Pets":"Mascotas", "Units is unavailable.":"Unidades no está disponible.",
	"Select game data that includes Units.":"Elegí datos del juego que incluyan Unidades.",
	"Missing Units resource: %s":"Falta un recurso de Unidades: %s", "Back to Home":"Volver a Inicio", "Battle":"Combate",
	"Unit slot %d":"Puesto de unidad %d", "Pet slot %d":"Puesto de mascota %d", "Pet %d":"Mascota %d", "Page %d":"Página %d",
	"Switch unit":"Cambiar unidad", "Equip unit":"Equipar unidad", "Remove":"Quitar", "Back":"Volver", "Close":"Cerrar",
	"Previous team":"Equipo anterior", "Next team":"Equipo siguiente", "Previous page":"Página anterior", "Next page":"Página siguiente",
	"Common":"Comunes", "Legendary":"Legendarias", "Skill details":"Detalle de habilidades", "Enhance":"Mejorar", "Awaken":"Despertar",
	"Material %d":"Material %d", "Reset":"Restablecer", "Active":"Activa", "Passive":"Pasiva", "Upgrade skill":"Mejorar habilidad",
	"Illustration":"Ilustración", "Full illustration unavailable offline":"Ilustración completa no disponible sin conexión", "Return":"Volver",
	"Enter encounter":"Entrar al encuentro", "Lv.%d":"Nv.%d", "Team %d":"Equipo %d", "Pet team %d":"Equipo de mascotas %d",
	"Max MP: %d":"PM máx.: %d", "MP speed: %d":"Vel. PM: %d", "Max level: %d → %d":"Nivel máx.: %d → %d",
	"Maximum level":"Nivel máximo", "Maximum rank":"Rango máximo", "XP gain: %s":"XP obtenida: %s", "+%d%% stats":"+%d%% atributos",
	"Active %d":"Activa %d", "Passive %d":"Pasiva %d", "One target":"Un objetivo", "All targets":"Todos los objetivos", "Support":"Apoyo",
	"Damage":"Daño", "Team attack":"Ataque del equipo", "Team defense":"Defensa del equipo", "Team critical":"Crítico del equipo",
	"Restore MP":"Recuperación de PM", "Healing":"Curación", "Stun chance":"Posibilidad de aturdir", "Reduce attack":"Reducir ataque",
	"Reduce defense":"Reducir defensa", "Reduce critical":"Reducir crítico", "Team bonuses":"Bonos del equipo", "Reduce enemy bonuses":"Reducir bonos rivales",
	"HP":"PV", "Attack":"Ataque", "Defense":"Defensa", "Critical rate":"Tasa crítica", "Critical multiplier":"Factor crítico", "MP capacity":"Capacidad de PM",
	"Enhanced":"Mejora aplicada", "Awakened":"Despertar completado", "Skill improved":"Habilidad mejorada", "Pet bonuses":"Bonos de mascotas",
	"Awakening":"Despertar", "XP: MAX":"XP: MÁX.", "Home":"Inicio", "Options":"Opciones", "Studio":"Estudio", "Mini Games":"Minijuegos"
}
# Each part occupies the corresponding side of the gap reserved in the SWF run.
const SPLIT_LINES := {29083:["Elige una unidad para ver su ficha. Pulsa", "para cambiarla por otra."]}
const LINES := {
	28946:["PV:"], 28948:["NIVEL"], 28962:["Mejorar"], 28964:["Mejorar"], 28989:["Nv."], 29027:["Nv."],
	29032:["Habilidad activa"], 29034:["Habilidad pasiva"], 29037:["Habilidades"], 29061:["Equipo de mascotas","Bonos"],
	29073:["Equipo"], 29075:["Bonos totales"],
	29094:["Mejora de unidad, habilidad y despertar"], 29099:["Mejora"], 29100:["Habilidad"], 29101:["Despertar"], 29102:["Sube el nivel de la unidad"],
	29103:["Aumenta el rango"], 29104:["Amplía el límite de nivel"], 29119:["Saldo insuficiente"], 29143:["Restablecer"],
	29158:["Límite alcanzado"], 29159:["Despierta para seguir"], 29161:["Nivel máximo"], 29165:["Requiere nivel máximo"],
	29166:["Llega al límite del tramo"], 29168:["Despertar máximo"], 29172:["Rango máximo"], 29200:["ILUSTRACIÓN"], 29202:["Tamaño completo"],
	29236:["Huir"], 29237:["Luchar"], 29261:["Quitar"], 29263:["Volver"],
	29307:["Página"], 29316:["Comunes"], 29317:["Legendarias"], 29321:["Volver"], 29326:["Primero elige un puesto de tu equipo de mascotas."]
}

static func text(key: String) -> String:
	if TranslationServer.get_locale().get_slice("_",0) == "es" and MESSAGES.has(key): return MESSAGES[key]
	return TranslationServer.translate(key)
