// JSON serialization for engine types, matching the backend/TypeScript engine shapes.
// The enum .name values ('runs','wide','noball','bye','legbye','bowled','striker'...)
// line up exactly with the strings the backend expects.
import '../engine/models.dart';

Map<String, dynamic> deliveryToJson(Delivery d) => {
      'outcome': d.outcome.name,
      'runs': d.runs,
      if (d.wicket != null)
        'wicket': {
          'type': d.wicket!.type.name,
          'who': d.wicket!.who.name,
          if (d.wicket!.fielderId != null) 'fielderId': d.wicket!.fielderId,
          'crossedBeforeRunout': d.wicket!.crossedBeforeRunout,
        },
      if (d.newBatterId != null) 'newBatterId': d.newBatterId,
      if (d.bowlerId != null) 'bowlerId': d.bowlerId,
    };

Map<String, dynamic> configToJson(InningsConfig c) => {
      'maxOvers': c.maxOvers,
      'battingOrder': c.battingOrder.map((p) => {'id': p.id, 'name': p.name}).toList(),
      'bowlers': c.bowlers.map((p) => {'id': p.id, 'name': p.name}).toList(),
      if (c.target != null) 'target': c.target,
    };

Map<String, dynamic> openToJson(InningsOpen o) => {
      'strikerId': o.strikerId,
      'nonStrikerId': o.nonStrikerId,
      'bowlerId': o.bowlerId,
    };
