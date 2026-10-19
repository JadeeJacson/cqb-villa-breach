# Run 3 (final) — verify_villa_full.tscn

checks=704 failed=0; Player walks 66/66 passed; Buddy walks 132/132 passed; nav-path leak check 0 undeclared crossings.

| route.direction | Player | frames | nav path m |
|---|---|---|---|
| route.entry.forward | true | 50 | 2.7 |
| route.entry.reverse | true | 48 | 2.7 |
| route.living_dining.forward | true | 41 | 2.3 |
| route.living_dining.reverse | true | 41 | 2.3 |
| route.table_flank.forward | true | 104 | 6.0 |
| route.table_flank.reverse | true | 104 | 6.0 |
| route.gallery.forward | true | 72 | 4.1 |
| route.gallery.reverse | true | 72 | 4.1 |
| route.stair.forward | true | 204 | 11.2 |
| route.stair.reverse | true | 176 | 11.2 |
| route.full.forward | true | 380 | 21.5 |
| route.full.reverse | true | 351 | 21.5 |
| service.front_to_kitchen.forward | true | 250 | 14.7 |
| service.front_to_kitchen.reverse | true | 253 | 14.7 |
| service.rear_to_kitchen.forward | true | 184 | 10.9 |
| service.rear_to_kitchen.reverse | true | 184 | 10.9 |
| service.side_to_kitchen.forward | true | 166 | 9.5 |
| service.side_to_kitchen.reverse | true | 173 | 9.5 |
| service.kitchen_to_utility.forward | true | 158 | 9.2 |
| service.kitchen_to_utility.reverse | true | 158 | 9.2 |
| service.kitchen_to_garage_bench.forward | true | 135 | 7.9 |
| service.kitchen_to_garage_bench.reverse | true | 135 | 7.9 |
| m1.route.living_hall.forward | true | 108 | 6.3 |
| m1.route.living_hall.reverse | true | 108 | 6.3 |
| m1.route.hall_study.forward | true | 88 | 5.0 |
| m1.route.hall_study.reverse | true | 88 | 5.0 |
| m1.route.hall_courtyard.forward | true | 88 | 5.0 |
| m1.route.hall_courtyard.reverse | true | 88 | 5.0 |
| m1.route.hall_storage.forward | true | 132 | 7.6 |
| m1.route.hall_storage.reverse | true | 132 | 7.6 |
| m1.route.study_yard.forward | true | 78 | 4.5 |
| m1.route.study_yard.reverse | true | 78 | 4.5 |
| m1.route.storage_yard.forward | true | 141 | 8.2 |
| m1.route.storage_yard.reverse | true | 141 | 8.2 |
| m1.route.courtyard_yard.forward | true | 115 | 6.7 |
| m1.route.courtyard_yard.reverse | true | 115 | 6.7 |
| m1.route.yard_rear.forward | true | 271 | 16.0 |
| m1.route.yard_rear.reverse | true | 271 | 16.0 |
| m1.route.gallery_hall.forward | true | 109 | 6.2 |
| m1.route.gallery_hall.reverse | true | 109 | 6.2 |
| m1.route.hall_bedroom_b.forward | true | 83 | 4.7 |
| m1.route.hall_bedroom_b.reverse | true | 84 | 4.7 |
| m1.route.hall_bath.forward | true | 92 | 5.3 |
| m1.route.hall_bath.reverse | true | 92 | 5.3 |
| m1.route.hall_master.forward | true | 127 | 7.4 |
| m1.route.hall_master.reverse | true | 127 | 7.4 |
| m1.route.master_closet.forward | true | 78 | 4.5 |
| m1.route.master_closet.reverse | true | 78 | 4.5 |
| m1.route.master_bath.forward | true | 80 | 4.6 |
| m1.route.master_bath.reverse | true | 80 | 4.6 |
| m1.route.gallery_lounge.forward | true | 120 | 6.9 |
| m1.route.gallery_lounge.reverse | true | 120 | 6.9 |
| m1.route.lounge_terrace.forward | true | 79 | 4.6 |
| m1.route.lounge_terrace.reverse | true | 79 | 4.6 |
| m1.route.gallery_north_bedroom.forward | true | 72 | 4.0 |
| m1.route.gallery_north_bedroom.reverse | true | 72 | 4.0 |
| m1.route.north_bedroom_window.forward | true | 57 | 3.3 |
| m1.route.north_bedroom_window.reverse | true | 57 | 3.3 |
| m1.mission.front_to_master.forward | true | 552 | 31.6 |
| m1.mission.front_to_master.reverse | true | 523 | 31.6 |
| m1.mission.rear_to_north_bedroom.forward | true | 690 | 40.0 |
| m1.mission.rear_to_north_bedroom.reverse | true | 662 | 40.0 |
| m1.mission.west_to_terrace.forward | true | 839 | 48.6 |
| m1.mission.west_to_terrace.reverse | true | 781 | 46.9 |
| m1.mission.side_to_bath.forward | true | 776 | 44.5 |
| m1.mission.side_to_bath.reverse | true | 754 | 44.5 |
[M1-STATS] {"bedroom_colliders":19,"doors":22,"grey_boxes":80,"occluders":50,"portals":32,"rooms":29}
[M1-NAV] { "ready": true, "reason": "queryable", "polygons": 388, "elapsed_ms": 97, "diagnostics": { "baking": false, "polygons": 388, "region_iteration": 2, "map_iteration": 2, "region_async_iterations": false, "map_async_iterations": true, "map_active": true, "server_bounds": "[P: (-10.485, 0.135,
