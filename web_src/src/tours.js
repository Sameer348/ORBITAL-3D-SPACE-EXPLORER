// Cinematic journeys: each step flies to a target, then holds while the camera drifts.
// d: distance as a multiple of the target's focus distance; th/ph: camera angles.
export const TOURS = {
  grand: [
    { id: 'sun', d: 2.2, ph: 1.25, hold: 5, title: 'The Sun', text: 'Our star holds 99.86% of all the mass in the Solar System.' },
    { id: 'mercury', d: 1, ph: 1.3, hold: 4, title: 'Mercury', text: 'Scorched by day, frozen by night, with almost no air to hold heat.' },
    { id: 'venus', d: 1, ph: 1.2, hold: 4, title: 'Venus', text: 'Thick clouds of sulfuric acid trap heat hotter than a pizza oven.' },
    { id: 'earth', d: 0.9, ph: 1.15, hold: 6, title: 'Earth', text: 'Watch the city lights spread across the night side as the planet turns.' },
    { id: 'moon', d: 1.2, ph: 1.3, hold: 4, title: 'The Moon', text: 'Ancient lava plains form the dark patches you can see from Earth.' },
    { id: 'mars', d: 1, ph: 1.2, hold: 5, title: 'Mars', text: 'Polar ice caps, rust-red dust and a canyon as long as a continent.' },
    { id: 'belt', d: 1, ph: 1.45, hold: 5, title: 'Asteroid Belt', text: 'Millions of rocky leftovers from the birth of the planets.' },
    { id: 'jupiter', d: 1, ph: 1.4, hold: 6, title: 'Jupiter', text: 'The Great Red Spot is a storm wider than our whole planet.' },
    { id: 'io', d: 1.4, ph: 1.3, hold: 4, title: 'Io', text: 'Squeezed by Jupiter\'s gravity, Io erupts with hundreds of volcanoes.' },
    { id: 'saturn', d: 0.9, ph: 1.42, hold: 7, title: 'Saturn', text: 'Its rings are ice and rock, hundreds of thousands of kilometres wide yet razor thin.' },
    { id: 'uranus', d: 1, ph: 1.2, hold: 4, title: 'Uranus', text: 'Knocked on its side, Uranus rolls around the Sun.' },
    { id: 'neptune', d: 1, ph: 1.2, hold: 4, title: 'Neptune', text: 'The fastest winds in the Solar System howl through its blue sky.' },
    { id: 'pluto', d: 1.3, ph: 1.2, hold: 5, title: 'Pluto', text: 'A frozen heart of nitrogen ice at the edge of the planetary system.' },
    { id: 'sun', dist: 900, ph: 0.6, hold: 6, fly: 4, title: 'Home', text: 'From out here, every world we visited fits inside a single glance.' },
  ],
  rings: [
    { id: 'saturn', d: 2.2, ph: 1.0, hold: 3, title: 'Approach', text: 'Saturn and its rings, tilted 27 degrees to its orbit.' },
    { id: 'saturn', d: 0.42, ph: 1.555, th: 0.6, hold: 7, fly: 4, title: 'Ring Plane', text: 'Skimming the ring plane: countless ice chunks catch the sunlight.' },
    { id: 'saturn', d: 0.6, ph: 1.9, th: 2.2, hold: 5, fly: 4, title: 'Under the Rings', text: 'From below, sunlight filters through the thinner parts of the rings.' },
    { id: 'enceladus', d: 1.4, ph: 1.3, hold: 4, title: 'Enceladus', text: 'Geysers at its south pole spray water from a hidden ocean.' },
    { id: 'titan', d: 1.2, ph: 1.3, hold: 5, title: 'Titan', text: 'A moon with a thick orange sky and lakes of liquid methane.' },
  ],
  jovian: [
    { id: 'jupiter', d: 1.6, ph: 1.3, hold: 4, title: 'Jupiter System', text: 'Four large moons, discovered by Galileo in 1610.' },
    { id: 'io', d: 1.2, ph: 1.3, hold: 5, title: 'Io', text: 'The most volcanic world we know.' },
    { id: 'europa', d: 1.2, ph: 1.3, hold: 5, title: 'Europa', text: 'Cracks in the ice shell hint at an ocean below.' },
    { id: 'ganymede', d: 1.2, ph: 1.3, hold: 5, title: 'Ganymede', text: 'Larger than Mercury, with its own magnetic field.' },
    { id: 'callisto', d: 1.2, ph: 1.3, hold: 5, title: 'Callisto', text: 'Covered in craters, its surface is about four billion years old.' },
    { id: 'jupiter', d: 0.55, ph: 1.75, hold: 6, title: 'Great Red Spot', text: 'Cloud bands flow in opposite directions at different latitudes.' },
  ],
  comet: [
    { id: 'halley', d: 1.6, ph: 1.2, hold: 6, date: Date.UTC(2061, 5, 20), title: 'Halley, 2061', text: 'Jumping to June 2061, a few weeks before Halley\'s next closest approach to the Sun.' },
    { id: 'halley', d: 5, ph: 0.9, hold: 6, title: 'Two Tails', text: 'A straight blue ion tail and a curved dusty tail both point away from the Sun.' },
    { id: 'sun', d: 3.5, ph: 0.8, hold: 5, title: 'Inner System', text: 'Sunlight heats the nucleus, boiling off gas and dust.' },
  ],
  deep: [
    { id: 'sun', dist: 600, ph: 0.9, hold: 3, fly: 3, title: 'Leaving Home', text: 'Pulling back beyond the orbit of Pluto.' },
    { id: 'galaxy', d: 1, ph: 1.0, hold: 7, fly: 5, title: 'A Spiral Galaxy', text: 'Hundreds of billions of stars wound into spiral arms.' },
    { id: 'blackhole', d: 1, ph: 1.45, hold: 8, fly: 5, title: 'Black Hole', text: 'Gas spirals in, heating to millions of degrees before crossing the event horizon.' },
    { id: 'sun', d: 3, ph: 1.1, hold: 4, fly: 5, title: 'Return', text: 'Back to the warmth of our own star.' },
  ],
};
