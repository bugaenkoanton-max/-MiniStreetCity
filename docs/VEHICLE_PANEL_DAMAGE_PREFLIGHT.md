# Vehicle damage: separate bumper response

Based on build 89. Front and rear bumper ranks now use separate cosmetic wear. Movement direction provides the leading end for road collisions; the boss's direction provides a coarse panel for its strike. This is not a contact-manifold solver. Side values are tracked but do not yet drive side art. Existing global paint, glass, lamps and smoke, arcade collision, and handling remain unchanged.

Linux Swift 6.2.1: 111 Debug and 110 Release GameCore tests passed. Forward/reverse facade collisions, yaw, bounds and independent accumulation were checked. CityScene and VehicleDamageArt passed Swift syntax parsing. The debug capture helper now checks exclusive front/rear bumper motion and restoration, but it has not run in RealityKit. No assets, version or IPA changed, no workflow dispatched.
