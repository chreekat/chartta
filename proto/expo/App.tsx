import { StatusBar } from 'expo-status-bar';
import { useState } from 'react';
import { Button, StyleSheet, View } from 'react-native';
import Svg, { Circle } from 'react-native-svg';

import FakeMap from './assets/fakemap.svg';

// Map sheet coordinates; the SVG's viewBox is 360x640.
const MAP_W = 360;
const MAP_H = 640;
const HERE = { x: 140, y: 400 };

export default function App() {
  const [showHere, setShowHere] = useState(false);
  return (
    <View style={styles.container}>
      <View style={styles.map}>
        <FakeMap width="100%" height="100%" />
        {showHere && (
          <Svg style={StyleSheet.absoluteFill} viewBox={`0 0 ${MAP_W} ${MAP_H}`}>
            <Circle cx={HERE.x} cy={HERE.y} r={14} fill="#1a73e8" opacity={0.3} />
            <Circle cx={HERE.x} cy={HERE.y} r={6} fill="#1a73e8" stroke="#fff" strokeWidth={2} />
          </Svg>
        )}
      </View>
      <Button
        title={showHere ? 'Hide "you are here"' : 'Show "you are here"'}
        onPress={() => setShowHere((v) => !v)}
      />
      <StatusBar style="auto" />
    </View>
  );
}

const styles = StyleSheet.create({
  container: {
    flex: 1,
    backgroundColor: '#fff',
    paddingTop: 48,
    paddingBottom: 24,
    alignItems: 'center',
    justifyContent: 'space-between',
  },
  map: {
    width: '100%',
    aspectRatio: MAP_W / MAP_H,
    flexShrink: 1,
  },
});
